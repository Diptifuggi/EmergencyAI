import 'package:flutter/material.dart';

/// Central definition of routes and public-route guards.
class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String termsPrivacy = '/terms-privacy';
  static const String home = '/';
  static const String completeProfile = '/complete-profile';

  static const Set<String> publicRoutes = {
    splash,
    login,
    register,
    forgotPassword,
    termsPrivacy,
  };

  static final ValueNotifier<String> currentRouteNotifier =
      ValueNotifier<String>(home);

  static final AppRouteObserver observer = AppRouteObserver();

  static bool isPublicRoute(String? routeName) {
    return routeName != null && publicRoutes.contains(routeName);
  }

  static bool get isCurrentRoutePublic =>
      isPublicRoute(currentRouteNotifier.value);
}

class AppRouteObserver extends NavigatorObserver {
  void _update(Route<dynamic>? route) {
    if (route is PageRoute) {
      AppRoutes.currentRouteNotifier.value =
          route.settings.name ?? AppRoutes.home;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _update(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _update(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _update(newRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _update(previousRoute);
  }
}
