import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../models/app_update_info.dart';
import '../services/github_update_service.dart';
import '../services/update_native_bridge.dart';

enum UpdateFlowStatus {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  installing,
  awaitingPermission,
  readyToInstall,
  error,
}

class UpdateState {
  final UpdateFlowStatus status;
  final String installedVersion;
  final AppUpdateInfo? updateInfo;
  final double? downloadProgress;
  final int receivedBytes;
  final int totalBytes;
  final String? downloadedApkPath;
  final String? errorMessage;
  final String? checkErrorMessage;
  final bool isManualCheck;

  const UpdateState({
    this.status = UpdateFlowStatus.idle,
    this.installedVersion = AppConstants.appVersion,
    this.updateInfo,
    this.downloadProgress,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.downloadedApkPath,
    this.errorMessage,
    this.checkErrorMessage,
    this.isManualCheck = false,
  });

  /// True whenever a newer GitHub release is currently confirmed online and must be installed.
  bool get isForceUpdateBlocking {
    final info = updateInfo;
    if (info == null || !info.isUpdateAvailable) return false;
    return status == UpdateFlowStatus.updateAvailable ||
        status == UpdateFlowStatus.downloading ||
        status == UpdateFlowStatus.installing ||
        status == UpdateFlowStatus.awaitingPermission ||
        status == UpdateFlowStatus.readyToInstall;
  }

  UpdateState copyWith({
    UpdateFlowStatus? status,
    String? installedVersion,
    AppUpdateInfo? updateInfo,
    bool clearUpdateInfo = false,
    double? downloadProgress,
    bool clearDownloadProgress = false,
    int? receivedBytes,
    int? totalBytes,
    String? downloadedApkPath,
    bool clearDownloadedApkPath = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? checkErrorMessage,
    bool clearCheckErrorMessage = false,
    bool? isManualCheck,
  }) {
    return UpdateState(
      status: status ?? this.status,
      installedVersion: installedVersion ?? this.installedVersion,
      updateInfo: clearUpdateInfo ? null : (updateInfo ?? this.updateInfo),
      downloadProgress: clearDownloadProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedApkPath: clearDownloadedApkPath
          ? null
          : (downloadedApkPath ?? this.downloadedApkPath),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      checkErrorMessage: clearCheckErrorMessage
          ? null
          : (checkErrorMessage ?? this.checkErrorMessage),
      isManualCheck: isManualCheck ?? this.isManualCheck,
    );
  }
}

final updateServiceProvider = Provider<GitHubUpdateService>((ref) {
  return const GitHubUpdateService();
});

final updateNativeBridgeProvider = Provider<UpdateNativeBridge>((ref) {
  return const UpdateNativeBridge();
});

final updateProvider = StateNotifierProvider<UpdateNotifier, UpdateState>((ref) {
  return UpdateNotifier(
    service: ref.watch(updateServiceProvider),
    bridge: ref.watch(updateNativeBridgeProvider),
  );
});

class UpdateNotifier extends StateNotifier<UpdateState> {
  final GitHubUpdateService _service;
  final UpdateNativeBridge _bridge;

  InstalledAppInfo? _installedInfo;
  bool _isChecking = false;
  bool _cancelRequested = false;
  DateTime? _lastAutoCheckAt;

  static const Duration _autoCheckCooldown = Duration(minutes: 1);

  UpdateNotifier({
    required GitHubUpdateService service,
    required UpdateNativeBridge bridge,
  })  : _service = service,
        _bridge = bridge,
        super(const UpdateState());

  Future<InstalledAppInfo?> _loadInstalledInfo() async {
    final info = await _bridge.getInstalledAppInfo();
    if (info != null) {
      _installedInfo = info;
    }
    return _installedInfo;
  }

  /// Checks GitHub for a newer release.
  /// Returns the resulting [UpdateCheckResult] (or `null` if skipped due to an in-flight operation).
  Future<UpdateCheckResult?> checkForUpdates({bool manual = false}) async {
    if (_isChecking ||
        state.status == UpdateFlowStatus.downloading ||
        state.status == UpdateFlowStatus.installing) {
      return null;
    }

    _isChecking = true;
    final wasBlocking = state.isForceUpdateBlocking;

    if (!wasBlocking) {
      state = state.copyWith(
        status: UpdateFlowStatus.checking,
        isManualCheck: manual,
        clearCheckErrorMessage: true,
        clearErrorMessage: true,
      );
    } else {
      state = state.copyWith(
        isManualCheck: manual,
        clearCheckErrorMessage: true,
        clearErrorMessage: true,
      );
    }

    try {
      final installedInfo = await _loadInstalledInfo();
      final currentVersion = installedInfo?.versionName ?? AppConstants.appVersion;
      final supportedAbis = (installedInfo != null && installedInfo.supportedAbis.isNotEmpty)
          ? installedInfo.supportedAbis
          : const ['arm64-v8a'];

      if (!manual) {
        _lastAutoCheckAt = DateTime.now();
      }

      final result = await _service.checkForUpdate(
        currentVersion: currentVersion,
        supportedAbis: supportedAbis,
      );

      if (!mounted) return result;

      if (result.status == UpdateCheckStatus.updateAvailable && result.updateInfo != null) {
        final newInfo = result.updateInfo!;
        final sameVersionReady = state.downloadedApkPath != null &&
            state.updateInfo?.tagName == newInfo.tagName &&
            (state.status == UpdateFlowStatus.readyToInstall ||
                state.status == UpdateFlowStatus.awaitingPermission);

        state = state.copyWith(
          status: sameVersionReady ? state.status : UpdateFlowStatus.updateAvailable,
          installedVersion: currentVersion,
          updateInfo: newInfo,
          isManualCheck: manual,
          clearCheckErrorMessage: true,
          clearErrorMessage: true,
        );
      } else if (result.status == UpdateCheckStatus.upToDate) {
        if (state.downloadedApkPath != null) {
          await _bridge.clearUpdatesCache();
        }
        state = state.copyWith(
          status: UpdateFlowStatus.upToDate,
          installedVersion: currentVersion,
          updateInfo: result.updateInfo,
          isManualCheck: manual,
          clearDownloadedApkPath: true,
          clearDownloadProgress: true,
          clearErrorMessage: true,
          clearCheckErrorMessage: true,
        );
      } else {
        // Offline / unreachable / API error: never lock out users without a confirmed online update.
        state = state.copyWith(
          status: UpdateFlowStatus.error,
          installedVersion: currentVersion,
          clearUpdateInfo: true,
          clearDownloadProgress: true,
          clearDownloadedApkPath: true,
          clearErrorMessage: true,
          checkErrorMessage: result.errorMessage ?? 'Unable to check for updates.',
          isManualCheck: manual,
        );
      }

      return result;
    } finally {
      _isChecking = false;
    }
  }

  /// Handles app foreground resume events without disrupting active downloads or installer flows.
  Future<void> onAppResumed() async {
    if (state.status == UpdateFlowStatus.downloading ||
        state.status == UpdateFlowStatus.installing) {
      return;
    }

    if (state.status == UpdateFlowStatus.awaitingPermission) {
      final allowed = await _bridge.canInstallPackages();
      if (!mounted) return;
      if (allowed && state.downloadedApkPath != null) {
        await installDownloadedApk();
      }
      return;
    }

    if (state.status == UpdateFlowStatus.readyToInstall && state.updateInfo != null) {
      final installedInfo = await _loadInstalledInfo();
      if (!mounted) return;
      if (installedInfo != null) {
        final installed = AppVersion.tryParse(installedInfo.versionName);
        final target = AppVersion.tryParse(state.updateInfo!.latestVersion);
        if (installed != null && target != null && !target.isNewerThan(installed)) {
          await _bridge.clearUpdatesCache();
          state = state.copyWith(
            status: UpdateFlowStatus.upToDate,
            installedVersion: installedInfo.versionName,
            clearUpdateInfo: true,
            clearDownloadedApkPath: true,
            clearDownloadProgress: true,
            clearErrorMessage: true,
          );
          return;
        }
      }
      // Keep the readyToInstall screen visible so the user can tap Install again if cancelled.
      return;
    }

    final lastCheck = _lastAutoCheckAt;
    if (!state.isForceUpdateBlocking &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck) < _autoCheckCooldown) {
      return;
    }

    await checkForUpdates(manual: false);
  }

  /// Downloads the matching ABI APK for the confirmed release and launches the Android installer.
  Future<void> startDownloadAndInstall() async {
    final info = state.updateInfo;
    if (info == null) return;

    final asset = info.selectedAsset;
    if (asset == null) {
      await openReleasePageInBrowser();
      return;
    }

    final installedInfo = await _loadInstalledInfo();
    final updatesDir = installedInfo?.updatesDir ?? '';
    if (updatesDir.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Unable to access update cache directory. Try opening the release on GitHub.',
      );
      return;
    }

    _cancelRequested = false;
    state = state.copyWith(
      status: UpdateFlowStatus.downloading,
      downloadProgress: asset.sizeBytes > 0 ? 0.0 : null,
      receivedBytes: 0,
      totalBytes: asset.sizeBytes,
      clearDownloadedApkPath: true,
      clearErrorMessage: true,
    );

    var lastReportedBytes = 0;
    try {
      final apkPath = await _service.downloadApk(
        asset: asset,
        destinationDir: updatesDir,
        userAgentVersion: state.installedVersion,
        isCancelled: () => _cancelRequested,
        onProgress: (received, total) {
          if (!mounted) return;
          final shouldEmit = received == 0 ||
              (total > 0 && received >= total) ||
              (received - lastReportedBytes) >= 65536;
          if (!shouldEmit) return;
          lastReportedBytes = received;

          state = state.copyWith(
            receivedBytes: received,
            totalBytes: total,
            downloadProgress: total > 0 ? (received / total).clamp(0.0, 1.0) : null,
          );
        },
      );

      if (!mounted) return;
      state = state.copyWith(
        status: UpdateFlowStatus.installing,
        downloadedApkPath: apkPath,
        downloadProgress: 1.0,
        clearErrorMessage: true,
      );

      await installDownloadedApk();
    } on UpdateDownloadCancelledException {
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateFlowStatus.updateAvailable,
        clearDownloadProgress: true,
        receivedBytes: 0,
        clearErrorMessage: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateFlowStatus.updateAvailable,
        clearDownloadProgress: true,
        receivedBytes: 0,
        errorMessage: 'Download failed: ${e.toString().replaceFirst('HttpException: ', '')}',
      );
    }
  }

  /// Verifies and launches the Android package installer for an already-downloaded APK.
  Future<void> installDownloadedApk() async {
    final apkPath = state.downloadedApkPath;
    if (apkPath == null || apkPath.isEmpty) {
      await startDownloadAndInstall();
      return;
    }

    state = state.copyWith(
      status: UpdateFlowStatus.installing,
      clearErrorMessage: true,
    );

    final launchResult = await _bridge.installApk(
      filePath: apkPath,
      expectedSha256: state.updateInfo?.selectedAsset?.sha256Digest,
    );

    if (!mounted) return;

    switch (launchResult.status) {
      case ApkInstallLaunchStatus.launched:
        state = state.copyWith(
          status: UpdateFlowStatus.readyToInstall,
          clearErrorMessage: true,
        );
        break;
      case ApkInstallLaunchStatus.permissionRequired:
        state = state.copyWith(
          status: UpdateFlowStatus.awaitingPermission,
          clearErrorMessage: true,
        );
        break;
      case ApkInstallLaunchStatus.error:
        final shouldClearFile = launchResult.errorCode == 'HASH_MISMATCH' ||
            launchResult.errorCode == 'INVALID_APK' ||
            launchResult.errorCode == 'FILE_NOT_FOUND';
        state = state.copyWith(
          status: UpdateFlowStatus.updateAvailable,
          clearDownloadedApkPath: shouldClearFile,
          clearDownloadProgress: shouldClearFile,
          errorMessage: launchResult.errorMessage ?? 'Unable to launch update installer.',
        );
        break;
    }
  }

  /// Cancels an active APK download.
  void cancelDownload() {
    _cancelRequested = true;
  }

  /// Opens Android's "Install unknown apps" setting for NoteFlow.
  Future<void> openInstallPermissionSettings() async {
    final opened = await _bridge.openInstallPermissionSettings();
    if (!opened && mounted) {
      state = state.copyWith(
        errorMessage: 'Unable to open install permission settings. Enable it manually in Settings.',
      );
    }
  }

  /// Opens the GitHub Release page in the system browser as a fallback.
  Future<void> openReleasePageInBrowser() async {
    final url = state.updateInfo?.htmlUrl ?? GitHubUpdateService.releasesPageUrl;
    final opened = await _bridge.openUrl(url);
    if (!opened && mounted) {
      state = state.copyWith(
        errorMessage: 'No browser found to open the GitHub release page.',
      );
    }
  }
}
