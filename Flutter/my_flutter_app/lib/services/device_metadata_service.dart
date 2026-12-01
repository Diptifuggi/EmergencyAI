import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'auth_storage_service.dart';

class DeviceMetadataService {
  static Map<String, dynamic>? _buildMetadata({
    required String deviceId,
    required String platform,
    required String osVersion,
    required String appVersion,
    required String model,
  }) {
    if ([platform, osVersion, appVersion, model]
        .any((value) => value.trim().isEmpty)) {
      return null;
    }
    return {
      'device_id': deviceId,
      'platform': platform,
      'os_version': osVersion,
      'app_version': appVersion,
      'device_model': model,
    };
  }

  static Future<Map<String, dynamic>?> collect() async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final deviceId = await AuthStorageService.getOrCreateDeviceId();
      final packageInfo = await PackageInfo.fromPlatform();
      final deviceInfo = DeviceInfoPlugin();

      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        return _buildMetadata(
          deviceId: deviceId,
          platform: 'android',
          osVersion: info.version.release,
          appVersion: packageInfo.version,
          model: info.model,
        );
      }
      if (Platform.isIOS) {
        final info = await deviceInfo.iosInfo;
        return _buildMetadata(
          deviceId: deviceId,
          platform: 'ios',
          osVersion: info.systemVersion,
          appVersion: packageInfo.version,
          model: info.model,
        );
      }
      return null;
    } on MissingPluginException {
      debugPrint('Device metadata is unavailable on this platform.');
      return null;
    } on PlatformException catch (error) {
      debugPrint('Device metadata unavailable: ${error.code}');
      return null;
    }
  }
}
