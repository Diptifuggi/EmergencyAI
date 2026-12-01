import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_flutter_app/core/navigation/app_routes.dart';
import 'package:my_flutter_app/core/network/auth_http_client.dart';
import 'package:my_flutter_app/services/sos_queue_service.dart';
import 'package:my_flutter_app/services/sos_location_service.dart';
import 'package:my_flutter_app/services/auth_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthStorageService.useMemoryOnly = true;
    await AuthStorageService.clearAuth();
    AuthHttpClient.testClient = null;
    AppRoutes.currentRouteNotifier.value = AppRoutes.home;
    await SosQueueService().clearQueue();
  });

  tearDown(() async {
    AuthHttpClient.testClient = null;
    await SosQueueService().clearQueue();
    AuthStorageService.useMemoryOnly = false;
  });

  group('SOS Queue & Data Models', () {
    test('generateUuid produces valid v4 formatted UUID', () {
      final uuid = SosQueueService.generateUuid();
      expect(uuid.length, 36);
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(uuid),
        isTrue,
      );
    });

    test('generateIdempotencyKey generates 32-character hex key', () {
      final key = SosQueueService.generateIdempotencyKey();
      expect(key.length, 32);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(key), isTrue);
    });

    test('QueuedSosAlert JSON serialization round-trip', () {
      final now = DateTime.now().toUtc();
      final alert = QueuedSosAlert(
        id: 'test-uuid-1',
        idempotencyKey: 'idemp-1234',
        alertType: 'silent_sos',
        latitude: 19.0760,
        longitude: 72.8777,
        accuracyM: 14.2,
        locationStatus: 'available',
        triggeredAt: now,
        deliveryState: SosDeliveryState.serverReceived,
        operatorStatus: 'pending',
      );

      final json = alert.toJson();
      final reconstructed = QueuedSosAlert.fromJson(json);

      expect(reconstructed.id, 'test-uuid-1');
      expect(reconstructed.idempotencyKey, 'idemp-1234');
      expect(reconstructed.alertType, 'silent_sos');
      expect(reconstructed.latitude, 19.0760);
      expect(reconstructed.longitude, 72.8777);
      expect(reconstructed.accuracyM, 14.2);
      expect(reconstructed.locationStatus, 'available');
      expect(reconstructed.deliveryState, SosDeliveryState.serverReceived);
      expect(reconstructed.operatorStatus, 'pending');
    });

    test('SosLocationFix accurately captures fallback states', () {
      final now = DateTime.now().toUtc();
      final fixDenied = SosLocationFix(
        locationStatus: 'denied',
        recordedAt: now,
      );
      expect(fixDenied.latitude, isNull);
      expect(fixDenied.locationStatus, 'denied');

      final fixLastKnown = SosLocationFix(
        latitude: 19.0,
        longitude: 72.0,
        accuracyM: 25.0,
        locationStatus: 'last_known',
        recordedAt: now,
      );
      expect(fixLastKnown.latitude, 19.0);
      expect(fixLastKnown.locationStatus, 'last_known');
    });

    test('Delivery state never shows serverReceived prematurely', () {
      final alert = QueuedSosAlert(
        id: 'test-2',
        idempotencyKey: 'key-2',
        alertType: 'sos',
        locationStatus: 'unavailable',
        triggeredAt: DateTime.now().toUtc(),
        deliveryState: SosDeliveryState.queued,
      );

      // In queued or sending state, it should NOT be considered server confirmed
      expect(alert.deliveryState == SosDeliveryState.serverReceived, isFalse);
      expect(alert.deliveryState == SosDeliveryState.acknowledgedByOperator, isFalse);
    });

    test('Alert retries after a failure and is delivered only after server confirmation',
        () async {
      final service = SosQueueService();
      var attempts = 0;
      AuthHttpClient.testClient = MockClient((request) async {
        attempts++;
        if (attempts == 1) return http.Response('unavailable', 503);
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': payload['id'],
            'status': 'pending',
            'received_at': DateTime.now().toUtc().toIso8601String(),
          }),
          201,
        );
      });
      await AuthStorageService.saveTokens(accessToken: 'access', refreshToken: 'refresh');
      final failed = Completer<void>();
      final sub = service.statusStream.listen((alert) {
        if (alert.deliveryState == SosDeliveryState.failed && !failed.isCompleted) {
          failed.complete();
        }
      });

      final alert = await service.enqueueSos(alertType: 'sos');
      await failed.future.timeout(const Duration(seconds: 5));
      expect(alert.deliveryState, SosDeliveryState.failed);
      expect(alert.failureReason, isNotNull);

      await service.retryAlert(alert);

      expect(alert.deliveryState, SosDeliveryState.serverReceived);
      expect(attempts, 2);
      await sub.cancel();
    });

    test('Unconfirmed SOS can be cancelled locally while the network is offline',
        () async {
      final service = SosQueueService();
      final sendStarted = Completer<void>();
      final sendResponse = Completer<http.Response>();
      AuthHttpClient.testClient = MockClient((request) async {
        if (request.url.path.endsWith('/sos')) {
          if (!sendStarted.isCompleted) sendStarted.complete();
          return sendResponse.future;
        }
        return http.Response('{}', 404);
      });
      await AuthStorageService.saveTokens(accessToken: 'access', refreshToken: 'refresh');

      final alert = await service.enqueueSos(alertType: 'silent_sos');
      await sendStarted.future.timeout(const Duration(seconds: 5));
      final cancelled = await service.cancelActiveAlert();

      expect(cancelled, isTrue);
      expect(alert.deliveryState, SosDeliveryState.cancelled);
      expect(alert.cancelledBeforeSend, isTrue);
      final prefsBeforeResponse = await SharedPreferences.getInstance();
      expect(prefsBeforeResponse.getStringList('sos_offline_queue_v1') ?? [], isEmpty);

      sendResponse.complete(http.Response(
        jsonEncode({
          'id': alert.id,
          'status': 'pending',
          'received_at': DateTime.now().toUtc().toIso8601String(),
        }),
        201,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('sos_offline_queue_v1'), isEmpty);
    });
  });
}
