import 'package:flutter/foundation.dart';

import 'auth_storage_service.dart';

enum AuthStatus {
  loading,
  authenticated,
  unauthenticated,
}

/// Centralized auth state initialized once at app startup.
/// Distinguishes [AuthStatus.loading] from [AuthStatus.unauthenticated]
/// so UI/guards never treat "token not loaded yet" as logged out.
class AuthStateService {
  static final ValueNotifier<AuthStatus> statusNotifier =
      ValueNotifier<AuthStatus>(AuthStatus.loading);

  static Future<void>? _initFuture;

  static AuthStatus get status => statusNotifier.value;
  static bool get isLoading => status == AuthStatus.loading;
  static bool get isAuthenticated => status == AuthStatus.authenticated;

  static Future<void> initOnce() {
    _initFuture ??= _loadInitialState();
    return _initFuture!;
  }

  static Future<void> _loadInitialState() async {
    try {
      final loggedIn = await AuthStorageService.isLoggedIn();
      statusNotifier.value =
          loggedIn ? AuthStatus.authenticated : AuthStatus.unauthenticated;
    } catch (_) {
      statusNotifier.value = AuthStatus.unauthenticated;
    }
  }

  static void setAuthenticated() {
    statusNotifier.value = AuthStatus.authenticated;
  }

  static void setUnauthenticated() {
    statusNotifier.value = AuthStatus.unauthenticated;
  }

  @visibleForTesting
  static void resetForTest([AuthStatus initial = AuthStatus.loading]) {
    _initFuture = null;
    statusNotifier.value = initial;
  }
}
