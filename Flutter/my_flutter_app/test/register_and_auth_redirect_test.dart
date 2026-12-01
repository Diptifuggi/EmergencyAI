import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_flutter_app/core/navigation/app_routes.dart';
import 'package:my_flutter_app/core/navigation/auth_gate.dart';
import 'package:my_flutter_app/core/network/auth_http_client.dart';
import 'package:my_flutter_app/core/validation/profile_validators.dart';
import 'package:my_flutter_app/l10n/app_localizations.dart';
import 'package:my_flutter_app/screens/emergency_report_screen.dart';
import 'package:my_flutter_app/screens/edit_profile_screen.dart';
import 'package:my_flutter_app/screens/login_screen.dart';
import 'package:my_flutter_app/screens/register_screen.dart';
import 'package:my_flutter_app/services/auth_state_service.dart';
import 'package:my_flutter_app/services/auth_storage_service.dart';

Widget _wrapApp(
  Widget home, {
  RouteSettings? settings,
  ThemeData? theme,
  bool useAuthNavigatorKey = false,
}) {
  return MaterialApp(
    key: UniqueKey(),
    theme: theme,
    navigatorKey: useAuthNavigatorKey
        ? AuthHttpClient.navigatorKey
        : GlobalKey<NavigatorState>(),
    navigatorObservers: [AppRouteObserver()],
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    onGenerateRoute: (_) => MaterialPageRoute(
      settings: settings ?? const RouteSettings(name: AppRoutes.home),
      builder: (_) => home,
    ),
  );
}

Future<void> _fillValidRegisterForm(WidgetTester tester) async {
  // 1. Personal
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name *'), 'Priya Sharma');
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Home Address *'),
    '42 MG Road, Indiranagar, Bengaluru',
  );
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Age (1-120) *'), '26');

  // 2. Contacts
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Phone Number *'),
    '9876543210',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Alternate Phone (optional)'),
    '9876543211',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Guardian Phone *'),
    '9876543212',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Relation *'),
    'Mother',
  );

  // 3. Medical choices ('None' for both)
  final noneChips = find.widgetWithText(ChoiceChip, 'None');
  tester.widget<ChoiceChip>(noneChips.first).onSelected!(true);
  await tester.pump();
  tester.widget<ChoiceChip>(noneChips.last).onSelected!(true);
  await tester.pump();

  // 4. Account & Consent
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Email Address *'),
    'priya@example.com',
  );
  await tester.enterText(
    find.widgetWithText(
        TextFormField, 'Password (min 8, upper, lower, digit) *'),
    'StrongPass1',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Confirm Password *'),
    'StrongPass1',
  );

  final consentText = find.text(
    'I consent to sharing my medical details with emergency responders and operators when an SOS is triggered. This is optional; details are not saved without consent.',
  );
  final consentCard = find.ancestor(
    of: consentText,
    matching: find.byType(InkWell),
  );
  tester.widget<InkWell>(consentCard.first).onTap!();
  await tester.pump();
  final termsCheckbox = find.byType(CheckboxListTile).last;
  tester.widget<CheckboxListTile>(termsCheckbox).onChanged!(true);
  await tester.pump();
}

void _activateButton(WidgetTester tester, Finder finder) {
  final button = tester.widget<ElevatedButton>(finder);
  expect(button.onPressed, isNotNull);
  button.onPressed!();
}

Future<void> _pumpCleanRegisterApp(
  WidgetTester tester,
  Widget app,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(app);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthStorageService.useMemoryOnly = true;
    AuthHttpClient.testClient = null;
    AuthStateService.resetForTest(AuthStatus.unauthenticated);
    AppRoutes.currentRouteNotifier.value = AppRoutes.home;
    await AuthStorageService.clearAuth();
  });

  tearDown(() {
    AuthHttpClient.testClient = null;
    AuthStorageService.useMemoryOnly = false;
  });

  testWidgets(
      'Failed network call on RegisterScreen does not navigate to LoginScreen',
      (tester) async {
    final failingClient = MockClient((_) async {
      return http.Response(
        jsonEncode({'detail': 'Email already exists'}),
        409,
      );
    });

    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(
        RegisterScreen(httpClient: failingClient),
        settings: const RouteSettings(name: AppRoutes.register),
      ),
    );

    await _fillValidRegisterForm(tester);

    final submitBtn = find.widgetWithText(ElevatedButton, 'Create Account');
    _activateButton(tester, submitBtn);
    await tester.pump();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('This email is already registered'), findsOneWidget);
  });

  testWidgets('Registration 422 errors are shown under their matching fields',
      (tester) async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'code': 'validation_error',
            'message': 'Registration data is invalid.',
            'fields': [
              {'field': 'email', 'message': 'Enter a valid email address.'},
            ],
          }),
          422,
        ));
    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(RegisterScreen(httpClient: client)),
    );
    await _fillValidRegisterForm(tester);
    final button = find.widgetWithText(ElevatedButton, 'Create Account');
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    _activateButton(tester, button);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
        find.text('Registration failed. Please check inputs.'), findsNothing);
  });

  testWidgets('Registration normalizes phones and shows 409 on the email field',
      (tester) async {
    Map<String, dynamic>? sentBody;
    final client = MockClient((request) async {
      sentBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'detail': {
            'code': 'duplicate_email',
            'message': 'This email is already registered.',
            'fields': [
              {
                'field': 'email',
                'message': 'This email is already registered.'
              },
            ],
          },
        }),
        409,
      );
    });
    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(RegisterScreen(httpClient: client)),
    );
    await _fillValidRegisterForm(tester);
    final button = find.widgetWithText(ElevatedButton, 'Create Account');
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    _activateButton(tester, button);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(sentBody?['phone'], '+919876543210');
    expect(sentBody?['alternate_phone'], '+919876543211');
    expect(sentBody?['guardian_phone'], '+919876543212');
    expect(sentBody?['allergies'], 'None');
    expect(find.text('This email is already registered.'), findsOneWidget);
  });

  testWidgets(
      'Medical consent card is tappable and maintains readable contrast in both themes',
      (tester) async {
    double luminance(Color color) {
      double channel(int value) {
        final normalized = value / 255;
        return normalized <= 0.04045
            ? normalized / 12.92
            : math.pow((normalized + 0.055) / 1.055, 2.4).toDouble();
      }

      return 0.2126 * channel(color.red) +
          0.7152 * channel(color.green) +
          0.0722 * channel(color.blue);
    }

    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final theme = ThemeData(
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: brightness,
        ),
      );
      await tester.pumpWidget(_wrapApp(
        RegisterScreen(
          key: ValueKey(brightness),
          httpClient: MockClient((_) async => http.Response('{}', 500)),
        ),
        theme: theme,
      ));
      await tester.pumpAndSettle();
      final consentText = tester.widget<Text>(
        find.text(
          'I consent to sharing my medical details with emergency responders and operators when an SOS is triggered. This is optional; details are not saved without consent.',
        ),
      );
      final foreground = consentText.style!.color!;
      final background = theme.colorScheme.surface;
      final colors = [luminance(foreground), luminance(background)]..sort();
      expect(
        (colors[1] + 0.05) / (colors[0] + 0.05),
        greaterThanOrEqualTo(4.5),
        reason:
            'foreground=$foreground background=$background expected=${theme.colorScheme.onSurface} brightness=$brightness',
      );

      expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).value, isFalse);
      await tester.ensureVisible(find.text(
        'I consent to sharing my medical details with emergency responders and operators when an SOS is triggered. This is optional; details are not saved without consent.',
      ));
      await tester.tap(find.text(
        'I consent to sharing my medical details with emergency responders and operators when an SOS is triggered. This is optional; details are not saved without consent.',
      ));
      await tester.pump();
      expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);
    }
  });

  testWidgets(
      'RegisterScreen validates required fields and disables Submit until valid',
      (tester) async {
    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(
        const RegisterScreen(),
        settings: const RouteSettings(name: AppRoutes.register),
      ),
    );

    // Initially Submit button is disabled
    final initialBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Create Account'),
    );
    expect(initialBtn.onPressed, isNull);

    // Fill all fields validly -> Submit becomes enabled
    await _fillValidRegisterForm(tester);
    final enabledBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Create Account'),
    );
    expect(enabledBtn.onPressed, isNotNull);

    // Selecting 'Yes, details' on Allergies without entering details disables Submit
    final yesChips = find.widgetWithText(ChoiceChip, 'Yes, details');
    await tester.ensureVisible(yesChips.first);
    await tester.tap(yesChips.first);
    await tester.pump();

    final disabledAgainBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Create Account'),
    );
    expect(disabledAgainBtn.onPressed, isNull);
  });

  test('Indian phone normalization accepts all supported prefixes', () {
    for (final input in [
      '+917202012287',
      '917202012287',
      '07202012287',
      '7202012287',
    ]) {
      expect(ProfileValidators.normalizeIndianPhone(input), '+917202012287');
    }
    expect(ProfileValidators.phoneInputValue('+917202012287'), '7202012287');
  });

  testWidgets('Register accepts an empty alternate phone and sends null',
      (tester) async {
    Map<String, dynamic>? sentBody;
    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(RegisterScreen(
        httpClient: MockClient((request) async {
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'detail': 'Email already exists'}),
            409,
          );
        }),
      )),
    );
    await _fillValidRegisterForm(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alternate Phone (optional)'),
      '',
    );
    final submit = find.widgetWithText(ElevatedButton, 'Create Account');
    final onPressed = tester.widget<ElevatedButton>(submit).onPressed;
    expect(onPressed, isNotNull);
    onPressed!();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(sentBody, isNotNull);
    expect(sentBody!['alternate_phone'], isNull);
  });

  testWidgets('Failed post-registration login routes to Sign In with success',
      (tester) async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      if (requests == 1) {
        return http.Response(jsonEncode({'id': 'created'}), 201);
      }
      return http.Response(jsonEncode({'detail': 'Unavailable'}), 503);
    });
    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(RegisterScreen(httpClient: client)),
    );
    await _fillValidRegisterForm(tester);
    final submit = find.widgetWithText(ElevatedButton, 'Create Account');
    _activateButton(tester, submit);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RegisterScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Account created! Please sign in.'), findsOneWidget);
  });

  testWidgets(
      'Edit Profile loads and saves with auth and an empty alternate phone',
      (tester) async {
    await AuthStorageService.saveTokens(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
    );
    final profile = <String, dynamic>{
      'user_id': 'a84d85e8-c5e4-4df5-b882-02ec94347d4c',
      'email': 'citizen@example.test',
      'full_name': 'Test Citizen',
      'phone': '+917202012287',
      'alternate_phone': '+919876543211',
      'guardian_phone': '+919876543212',
      'guardian_relation': 'Parent',
      'address': '42 Test Road, Bengaluru',
      'age': 30,
      'blood_group': 'unknown',
      'allergies': 'None',
      'medical_history': 'None',
      'medical_consent': true,
      'profile_completed': true,
    };
    final requests = <http.Request>[];
    AuthHttpClient.testClient = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode(profile), 200);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({...profile, ...body}), 200);
    });

    await _pumpCleanRegisterApp(
      tester,
      _wrapApp(
        const EditProfileScreen(),
        useAuthNavigatorKey: true,
      ),
    );

    expect(find.text('7202012287'), findsOneWidget);
    final alternate = find.widgetWithText(
      TextFormField,
      'Alternate Phone (optional)',
    );
    expect(find.text('Optional'), findsOneWidget);
    await tester.enterText(alternate, '');
    final save = find.widgetWithText(ElevatedButton, 'Save Profile Changes');
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
    _activateButton(tester, save);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(requests.map((request) => request.method), ['GET', 'PUT']);
    expect(
      requests.every(
        (request) =>
            request.headers['Authorization'] == 'Bearer test-access-token',
      ),
      isTrue,
    );
    expect(
      (jsonDecode(requests.last.body)
          as Map<String, dynamic>)['alternate_phone'],
      isNull,
    );
    expect(find.text('Profile updated successfully!'), findsOneWidget);
  });

  testWidgets('No-token auth gate routes away from Edit Profile',
      (tester) async {
    AuthStateService.resetForTest(AuthStatus.unauthenticated);
    var backendRequests = 0;
    AuthHttpClient.testClient = MockClient((_) async {
      backendRequests++;
      return http.Response(
        jsonEncode({'detail': 'Not authenticated'}),
        401,
      );
    });
    await tester.pumpWidget(MaterialApp(
      navigatorKey: AuthHttpClient.navigatorKey,
      navigatorObservers: [AppRouteObserver()],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const AuthGate(authenticatedChild: EditProfileScreen()),
    ));
    await tester.pump();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(EditProfileScreen), findsNothing);
    final response = await AuthHttpClient.get('/api/v1/users/me/profile');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(response.statusCode, 401);
    expect(jsonDecode(response.body)['message'], 'Please sign in again');
    expect(response.body, isNot(contains('Not authenticated')));
    expect(backendRequests, 0);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  test(
      'AuthHttpClient does not redirect on public routes or login/register 401',
      () async {
    int refreshCalls = 0;
    var profileCalls = 0;
    AuthHttpClient.testClient = MockClient((req) async {
      if (req.url.path.endsWith('/auth/refresh')) {
        refreshCalls++;
        return http.Response(
          jsonEncode({'access_token': 'new-acc', 'refresh_token': 'new-ref'}),
          200,
        );
      }
      if (req.url.path.endsWith('/users/me/profile')) {
        profileCalls++;
        return http.Response('{}', profileCalls == 1 ? 401 : 200);
      }
      return http.Response('Unauthorized', 401);
    });

    // Protected requests refresh even on public screens without redirecting.
    AppRoutes.currentRouteNotifier.value = AppRoutes.register;
    await AuthStorageService.saveTokens(
        accessToken: 'acc', refreshToken: 'ref');
    final r1 = await AuthHttpClient.get('/api/v1/users/me/profile');
    expect(r1.statusCode, 200);
    expect(refreshCalls, 1);
    expect(await AuthStorageService.isLoggedIn(), isTrue);

    // 401 on /api/v1/auth/login even from home route -> no refresh/logout/redirect
    AppRoutes.currentRouteNotifier.value = AppRoutes.home;
    refreshCalls = 0;
    final r2 = await AuthHttpClient.post('/api/v1/auth/login', body: '{}');
    expect(r2.statusCode, 401);
    expect(refreshCalls, 0);
    expect(await AuthStorageService.isLoggedIn(), isTrue);

    // 401 on /api/v1/auth/register -> no refresh/logout/redirect
    final r3 = await AuthHttpClient.post('/api/v1/auth/register', body: '{}');
    expect(r3.statusCode, 401);
    expect(refreshCalls, 0);
    expect(await AuthStorageService.isLoggedIn(), isTrue);
  });

  test('AuthHttpClient refreshes once and retries a protected request once',
      () async {
    AppRoutes.currentRouteNotifier.value = AppRoutes.home;
    var protectedCalls = 0;
    var refreshCalls = 0;
    AuthHttpClient.testClient = MockClient((request) async {
      if (request.url.path.endsWith('/auth/refresh')) {
        refreshCalls++;
        return http.Response(
          jsonEncode(
              {'access_token': 'new-access', 'refresh_token': 'new-refresh'}),
          200,
        );
      }
      protectedCalls++;
      if (protectedCalls == 1) return http.Response('Unauthorized', 401);
      expect(request.headers['Authorization'], 'Bearer new-access');
      return http.Response('{}', 200);
    });
    await AuthStorageService.saveTokens(
        accessToken: 'expired-access', refreshToken: 'refresh');

    final response = await AuthHttpClient.get('/api/v1/users/me/profile');

    expect(response.statusCode, 200);
    expect(protectedCalls, 2);
    expect(refreshCalls, 1);
    expect(await AuthStorageService.getRefreshToken(), 'new-refresh');
  });

  test(
      'AuthHttpClient logs out on 401 for signed-in user on protected route when refresh fails',
      () async {
    int refreshCalls = 0;
    AppRoutes.currentRouteNotifier.value = AppRoutes.home;

    AuthHttpClient.testClient = MockClient((req) async {
      if (req.url.path.endsWith('/auth/refresh')) {
        refreshCalls++;
      }
      return http.Response('Unauthorized', 401);
    });

    await AuthStorageService.saveTokens(
        accessToken: 'expired-acc', refreshToken: 'expired-ref');
    expect(AuthStateService.isAuthenticated, isTrue);

    final resp = await AuthHttpClient.get('/api/v1/users/me/profile');
    expect(resp.statusCode, 401);
    expect(refreshCalls, 1);
    expect(await AuthStorageService.isLoggedIn(), isFalse);
    expect(AuthStateService.status, AuthStatus.unauthenticated);
  });

  testWidgets(
      'RegisterScreen stays on screen for 60s without redirect while signed out',
      (tester) async {
    await tester.pumpWidget(
      _wrapApp(const EmergencyReportScreen(), useAuthNavigatorKey: true),
    );
    await tester.pump();

    AuthHttpClient.navigatorKey.currentState!.push(
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.login),
        builder: (_) => const LoginScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    AuthHttpClient.navigatorKey.currentState!.push(
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.register),
        builder: (_) => const RegisterScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(RegisterScreen), findsOneWidget);

    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 15));
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    }
  });
}
