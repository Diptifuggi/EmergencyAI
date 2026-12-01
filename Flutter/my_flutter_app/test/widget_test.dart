import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/main.dart';
import 'package:my_flutter_app/screens/login_screen.dart';
import 'package:my_flutter_app/services/auth_state_service.dart';

void main() {
  testWidgets('EmergencyIQ app loads', (WidgetTester tester) async {
    AuthStateService.resetForTest(AuthStatus.unauthenticated);
    await tester.pumpWidget(const EmergencyIqApp());
    await tester.pump();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
