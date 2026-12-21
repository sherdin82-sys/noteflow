import 'package:flutter/services.dart';

class InstalledAppInfo {
  final String versionName;
  final int versionCode;
  final List<String> supportedAbis;
  final String updatesDir;
  final bool canInstallPackages;

  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    required this.supportedAbis,
    required this.updatesDir,
    required this.canInstallPackages,
  });

  factory InstalledAppInfo.fromMap(Map<dynamic, dynamic> map) {
    final rawAbis = map['supportedAbis'];
    final abis = <String>[];
    if (rawAbis is List) {
      for (final item in rawAbis) {
        if (item is String && item.trim().isNotEmpty) {
          abis.add(item.trim());
        }
      }
    }

    return InstalledAppInfo(
      versionName: (map['versionName'] as String?)?.trim() ?? '0.0.0',
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      supportedAbis: abis,
      updatesDir: (map['updatesDir'] as String?)?.trim() ?? '',
      canInstallPackages: (map['canInstallPackages'] as bool?) ?? false,
    );
  }
}

enum ApkInstallLaunchStatus {
  launched,
  permissionRequired,
  error,
}

class ApkInstallLaunchResult {
  final ApkInstallLaunchStatus status;
  final String? errorCode;
  final String? errorMessage;

  const ApkInstallLaunchResult({
    required this.status,
    this.errorCode,
    this.errorMessage,
  });
}

class UpdateNativeBridge {
  static const MethodChannel _channel = MethodChannel('com.noteflow.app/updates');

  const UpdateNativeBridge();

  Future<InstalledAppInfo?> getInstalledAppInfo() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getInstalledAppInfo');
      if (raw == null) return null;
      return InstalledAppInfo.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openInstallPermissionSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openInstallPermissionSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<ApkInstallLaunchResult> installApk({
    required String filePath,
    String? expectedSha256,
  }) async {
    try {
      final res = await _channel.invokeMethod<String>('installApk', {
        'filePath': filePath,
        'expectedSha256': expectedSha256,
      });

      if (res == 'launched') {
        return const ApkInstallLaunchResult(status: ApkInstallLaunchStatus.launched);
      }
      if (res == 'permission_required') {
        return const ApkInstallLaunchResult(status: ApkInstallLaunchStatus.permissionRequired);
      }
      return const ApkInstallLaunchResult(
        status: ApkInstallLaunchStatus.error,
        errorCode: 'UNKNOWN_RESULT',
        errorMessage: 'Unexpected response from Android installer.',
      );
    } on PlatformException catch (e) {
      return ApkInstallLaunchResult(
        status: ApkInstallLaunchStatus.error,
        errorCode: e.code,
        errorMessage: e.message ?? 'Failed to install update APK.',
      );
    } catch (_) {
      return const ApkInstallLaunchResult(
        status: ApkInstallLaunchStatus.error,
        errorCode: 'INSTALL_EXCEPTION',
        errorMessage: 'Unable to launch Android installer.',
      );
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearUpdatesCache() async {
    try {
      await _channel.invokeMethod('clearUpdatesCache');
    } catch (_) {}
  }
}
