import 'package:flutter/material.dart';

import '../../screens/login_screen.dart';
import '../../services/auth_state_service.dart';

class AuthGate extends StatelessWidget {
  final Widget authenticatedChild;

  const AuthGate({super.key, required this.authenticatedChild});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AuthStatus>(
      valueListenable: AuthStateService.statusNotifier,
      builder: (context, status, _) {
        if (status == AuthStatus.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (status != AuthStatus.authenticated) {
          return const LoginScreen();
        }
        return authenticatedChild;
      },
    );
  }
}
