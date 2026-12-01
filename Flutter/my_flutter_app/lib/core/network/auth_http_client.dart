import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../screens/login_screen.dart';
import '../../services/auth_state_service.dart';
import '../../services/auth_storage_service.dart';
import '../navigation/app_routes.dart';
import 'api_client.dart';

class AuthHttpClient {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static Future<bool>? _refreshFuture;

  @visibleForTesting
  static http.Client? testClient;

  static Map<String, String> _buildHeaders(
    Map<String, String>? extra, {
    required String? accessToken,
    bool includeJsonContentType = true,
  }) {
    return {
      if (includeJsonContentType) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (extra != null) ...extra,
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };
  }

  static Future<bool> _refreshTokens() async {
    if (_refreshFuture != null) return _refreshFuture!;
    _refreshFuture = _doRefresh();
    try {
      return await _refreshFuture!;
    } finally {
      _refreshFuture = null;
    }
  }

  static Future<bool> _doRefresh() async {
    final refreshToken = await AuthStorageService.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }
    try {
      final baseUrl = await ApiClient.getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/auth/refresh');
      final client = testClient;
      final Future<http.Response> reqFuture = client != null
          ? client.post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json'
              },
              body: jsonEncode({'refresh_token': refreshToken}),
            )
          : http.post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json'
              },
              body: jsonEncode({'refresh_token': refreshToken}),
            );
      final resp = await reqFuture.timeout(const Duration(seconds: 12));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        await AuthStorageService.saveTokens(
          accessToken: data['access_token'] as String,
          refreshToken: data['refresh_token'] as String,
        );
        return true;
      }
      return false;
    } catch (_) {
      // Network error / offline: do not wipe local session on transient offline state
      return false;
    }
  }

  static bool _isAuthPublicEndpoint(Uri uri) {
    final p = uri.path;
    return p.endsWith('/auth/login') ||
        p.endsWith('/auth/register') ||
        p.endsWith('/auth/refresh');
  }

  static void _debugLogProfileAuthState(String? token) {
    if (!kDebugMode) return;
    var expiry = 'unavailable';
    try {
      final parts = token?.split('.');
      if (parts != null && parts.length == 3) {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        final expiresAt =
            payload is Map<String, dynamic> ? payload['exp'] : null;
        if (expiresAt is num) {
          expiry = DateTime.fromMillisecondsSinceEpoch(
            expiresAt.toInt() * 1000,
            isUtc: true,
          ).toIso8601String();
        }
      }
    } catch (_) {
      expiry = 'unavailable';
    }
    debugPrint(
      '[Auth] token_exists=${token != null && token.isNotEmpty} '
      'token_expiry_utc=$expiry header_name=Authorization',
    );
  }

  static Future<void> _handleSessionExpired({required String reason}) async {
    final alreadyAtSignedOutHome =
        AppRoutes.currentRouteNotifier.value == AppRoutes.home &&
            AuthStateService.status == AuthStatus.unauthenticated;
    if (kDebugMode) {
      debugPrint(
        '[AuthRedirect] Redirecting to LoginScreen: $reason (route=${AppRoutes.currentRouteNotifier.value})',
      );
    }
    await AuthStorageService.clearAuth();
    if (AppRoutes.isCurrentRoutePublic || alreadyAtSignedOutHome) return;
    final nav = navigatorKey.currentState;
    if (nav != null) {
      nav.pushAndRemoveUntil(
        MaterialPageRoute(
          settings: const RouteSettings(name: AppRoutes.login),
          builder: (_) =>
              const LoginScreen(initialMessage: 'Please sign in again'),
        ),
        (route) => route.isFirst,
      );
    }
  }

  static http.Response _authRequiredResponse() => http.Response(
        jsonEncode({
          'code': 'unauthorized',
          'message': 'Please sign in again',
        }),
        401,
        headers: {'Content-Type': 'application/json'},
      );

  static Future<http.Response> _sendAuthenticated(
    Uri uri,
    Future<http.Response> Function(String? accessToken) execute,
  ) async {
    final isPublic = _isAuthPublicEndpoint(uri);
    var refreshAttempted = false;
    var accessToken = await AuthStorageService.getAccessToken();

    if (!isPublic) {
      if (accessToken == null || accessToken.isEmpty) {
        if (uri.path.endsWith('/users/me/profile')) {
          _debugLogProfileAuthState(accessToken);
        }
        refreshAttempted = true;
        if (!await _refreshTokens()) {
          await _handleSessionExpired(
              reason: 'protected request without an access token');
          return _authRequiredResponse();
        }
        accessToken = await AuthStorageService.getAccessToken();
      }
    }

    var response = await execute(accessToken);
    if (response.statusCode != 401 || isPublic) return response;

    var refreshed = false;
    if (!refreshAttempted) {
      refreshAttempted = true;
      refreshed = await _refreshTokens();
    }
    if (refreshed) {
      accessToken = await AuthStorageService.getAccessToken();
      response = await execute(accessToken);
    }
    if (!refreshed || response.statusCode == 401) {
      await _handleSessionExpired(
        reason: refreshed
            ? '401 on ${uri.path} after token refresh'
            : '401 on ${uri.path} after refresh failure',
      );
      return _authRequiredResponse();
    }
    return response;
  }

  static Future<http.Response> send(
    String method,
    String path, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final baseUrl = await ApiClient.getBaseUrl();
    final uri = Uri.parse('$baseUrl$path');

    Future<http.Response> execute(String? accessToken) async {
      if (uri.path.endsWith('/users/me/profile')) {
        _debugLogProfileAuthState(accessToken);
      }
      final hdrs = _buildHeaders(headers, accessToken: accessToken);
      final client = testClient;
      if (client != null) {
        switch (method.toUpperCase()) {
          case 'GET':
            return client.get(uri, headers: hdrs).timeout(timeout);
          case 'POST':
            return client.post(uri, headers: hdrs, body: body).timeout(timeout);
          case 'PUT':
            return client.put(uri, headers: hdrs, body: body).timeout(timeout);
          case 'PATCH':
            return client
                .patch(uri, headers: hdrs, body: body)
                .timeout(timeout);
          case 'DELETE':
            return client
                .delete(uri, headers: hdrs, body: body)
                .timeout(timeout);
          default:
            throw UnsupportedError('Unsupported HTTP method: $method');
        }
      }
      switch (method.toUpperCase()) {
        case 'GET':
          return http.get(uri, headers: hdrs).timeout(timeout);
        case 'POST':
          return http.post(uri, headers: hdrs, body: body).timeout(timeout);
        case 'PUT':
          return http.put(uri, headers: hdrs, body: body).timeout(timeout);
        case 'PATCH':
          return http.patch(uri, headers: hdrs, body: body).timeout(timeout);
        case 'DELETE':
          return http.delete(uri, headers: hdrs, body: body).timeout(timeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    }

    return _sendAuthenticated(uri, execute);
  }

  static Future<http.Response> sendMultipart(
    Uri uri,
    Future<http.MultipartRequest> Function() requestFactory, {
    Duration timeout = const Duration(seconds: 30),
  }) {
    var firstRequest = true;
    return _sendAuthenticated(uri, (accessToken) async {
      final request = await requestFactory();
      if (!firstRequest && request.url != uri) {
        throw ArgumentError(
            'Multipart retry must use the original request URI');
      }
      firstRequest = false;
      request.headers.addAll(
        _buildHeaders(
          request.headers,
          accessToken: accessToken,
          includeJsonContentType: false,
        ),
      );
      final client = testClient ?? http.Client();
      try {
        final streamed = await client.send(request).timeout(timeout);
        return await http.Response.fromStream(streamed).timeout(timeout);
      } finally {
        if (testClient == null) client.close();
      }
    });
  }

  static Future<http.Response> get(
    String path, {
    Duration timeout = const Duration(seconds: 15),
  }) =>
      send('GET', path, timeout: timeout);

  static Future<http.Response> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 15),
  }) =>
      send('POST', path, body: body, headers: headers, timeout: timeout);

  static Future<http.Response> put(
    String path, {
    Object? body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 15),
  }) =>
      send('PUT', path, body: body, headers: headers, timeout: timeout);

  static Future<http.Response> delete(String path,
          {Duration timeout = const Duration(seconds: 15)}) =>
      send('DELETE', path, timeout: timeout);
}
