from fastapi import (
    FastAPI,
    HTTPException,
    Query,
    Request,
    WebSocket,
    WebSocketDisconnect,
)
from fastapi.middleware.cors import CORSMiddleware
from fastapi.exceptions import RequestValidationError
from fastapi.encoders import jsonable_encoder
from sqlalchemy import text
import time
import re
from fastapi.responses import JSONResponse

from .core.config import settings
from .core.logger import get_logger
from .core.database import Base, async_session, engine
from .core.dependencies import MissingAuthorizationError, OPERATOR_ROLES
from .core.exceptions import register_exception_handlers
from .core.security import decode_token
from .core.ws_manager import ws_manager
from .api.v1 import router as api_v1
from .services.auth_service import AuthService
from . import models as _models

logger = get_logger("app.main")


async def _log_schema_mismatches(conn) -> None:
    rows = (
        await conn.execute(
            text(
                "SELECT table_name, column_name "
                "FROM information_schema.columns "
                "WHERE table_schema = current_schema()"
            )
        )
    ).all()
    existing: dict[str, set[str]] = {}
    for table_name, column_name in rows:
        existing.setdefault(table_name, set()).add(column_name)

    for table in sorted(Base.metadata.tables.values(), key=lambda item: item.name):
        actual_columns = existing.get(table.name)
        if actual_columns is None:
            logger.error(
                "Database schema missing table=%s expected_columns=%s",
                table.name,
                sorted(column.name for column in table.columns),
            )
            continue
        missing_columns = sorted(
            column.name for column in table.columns if column.name not in actual_columns
        )
        if missing_columns:
            logger.error(
                "Database schema missing columns table=%s columns=%s",
                table.name,
                missing_columns,
            )


class RequestTimingMiddleware:
    """Log request timing at response delivery without logging request contents."""

    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        started_at = time.perf_counter()
        method = scope.get("method", "?")
        path = scope.get("path", "?")
        endpoint = re.sub(r"/[0-9a-fA-F-]{36}(?=/|$)", "/{id}", path)
        logger.info("HTTP request start method=%s endpoint=%s", method, endpoint)
        status_code = 500
        response_logged = False

        async def timed_send(message):
            nonlocal status_code, response_logged
            if message["type"] == "http.response.start":
                status_code = message["status"]
            await send(message)
            if (
                message["type"] == "http.response.body"
                and not message.get("more_body", False)
                and not response_logged
            ):
                response_logged = True
                logger.info(
                    "HTTP response method=%s endpoint=%s status=%d elapsed_ms=%.1f",
                    method,
                    endpoint,
                    status_code,
                    (time.perf_counter() - started_at) * 1000,
                )

        try:
            await self.app(scope, receive, timed_send)
        except Exception as exc:
            if not response_logged:
                logger.error(
                    "HTTP request failed method=%s endpoint=%s error_type=%s elapsed_ms=%.1f",
                    method,
                    endpoint,
                    type(exc).__name__,
                    (time.perf_counter() - started_at) * 1000,
                )
            raise

app = FastAPI(
    title="EmergencyIQ API",
    version="1.0.0",
    description=(
        "AI-Powered Emergency Dispatch Platform. "
        "Versioned under /api/v1 — additive fields are safe; clients should ignore unknown keys."
    ),
)
app.add_middleware(RequestTimingMiddleware)


@app.exception_handler(MissingAuthorizationError)
async def missing_authorization_error_handler(
    request: Request,
    exc: MissingAuthorizationError,
):
    return JSONResponse(
        status_code=401,
        content={"code": "unauthorized", "message": "Authorization header required"},
        headers={"WWW-Authenticate": "Bearer"},
    )


@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    if exc.status_code == 401:
        return JSONResponse(
            status_code=401,
            content={
                "code": "unauthorized",
                "message": "Could not validate credentials",
            },
            headers=exc.headers,
        )
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": jsonable_encoder(exc.detail)},
        headers=exc.headers,
    )


@app.exception_handler(RequestValidationError)
async def request_validation_error_handler(
    request: Request,
    exc: RequestValidationError,
):
    password_fields = {"password", "old_password", "new_password", "confirm_password"}
    has_password_error = any(
        str(error.get("loc", ())[-1]) in password_fields
        for error in exc.errors()
        if error.get("loc")
    )
    if request.url.path != "/api/v1/auth/register" and not has_password_error:
        return JSONResponse(
            status_code=422,
            content=jsonable_encoder({"detail": exc.errors()}),
        )

    fields = []
    for error in exc.errors():
        location = error.get("loc", ())
        field = str(location[-1]) if location else "request"
        message = str(error.get("msg", "Invalid value"))
        if field in {"body", "request"}:
            if "Passwords do not match" in message:
                field = "confirm_password"
            elif "Phone, alternate phone, and guardian phone" in message:
                field = "guardian_phone"
            elif message.lower().startswith("value error, password"):
                field = "password"
            else:
                field = "request"
        fields.append({"field": field, "message": message})

    logger.info(
        "Request validation failed field_names=%s",
        sorted({item["field"] for item in fields}),
    )
    message = (
        "Registration data is invalid."
        if request.url.path == "/api/v1/auth/register"
        else "Request data is invalid."
    )
    return JSONResponse(
        status_code=422,
        content={
            "code": "validation_error",
            "message": message,
            "fields": fields,
        },
    )


register_exception_handlers(app)

# Strict CORS allowlist from env (dashboard origin only; no wildcard)
_cors_origins = [o for o in (settings.ALLOWED_ORIGINS or []) if o != "*"]
if not _cors_origins:
    _cors_origins = ["http://localhost:5173", "http://127.0.0.1:5173"]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(api_v1.api_router, prefix="/api/v1")


@app.websocket("/ws/operator")
async def operator_websocket(
    websocket: WebSocket,
    token: str | None = Query(default=None),
):
    raw_token = token
    if not raw_token:
        auth_header = websocket.headers.get("authorization", "")
        if auth_header.lower().startswith("bearer "):
            raw_token = auth_header[7:].strip()

    if not raw_token:
        await websocket.close(code=1008)
        return

    try:
        payload = decode_token(raw_token)
        if not payload or payload.get("type") != "access":
            await websocket.close(code=1008)
            return
        async with async_session() as db:
            user = await AuthService.get_user_by_id(db, str(payload.get("sub")))
            if not user or not user.is_active or (user.role_name or "").lower() not in OPERATOR_ROLES:
                await websocket.close(code=1008)
                return
    except Exception:
        await websocket.close(code=1008)
        return

    await ws_manager.connect("operator", websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        await ws_manager.disconnect("operator", websocket)


@app.get("/")
async def root():
    return {
        "name": settings.APP_NAME,
        "api_version": "v1",
        "docs": "/docs",
        "health": "/api/v1/health",
        "emergency_calls": "/api/v1/emergency-calls",
    }

@app.on_event("startup")
async def startup_event():
    start = time.time()
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
            await _log_schema_mismatches(conn)
        logger.info("Database connection verified")
    except Exception as exc:
        logger.exception("Database connection failed: %s", exc)
    elapsed = time.time() - start
    logger.info("Startup complete in %.2f seconds", elapsed)
    logger.info("Audio detector backend: %s", settings.AUDIO_EVENT_DETECTOR_BACKEND)
    logger.info("Ollama model: %s", settings.OLLAMA_MODEL)

@app.on_event("shutdown")
async def shutdown_event():
    logger.info("Shutting down gracefully")
