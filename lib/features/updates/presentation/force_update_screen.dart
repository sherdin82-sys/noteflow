import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../providers/update_provider.dart';
import '../services/github_update_service.dart';

class ForceUpdateScreen extends ConsumerWidget {
  const ForceUpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(updateProvider);
    final notifier = ref.read(updateProvider.notifier);
    final info = updateState.updateInfo;
    if (info == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final surfaceColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final surfaceVariant =
        isDark ? AppColors.darkSurfaceVariant : AppColors.lightSurfaceVariant;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary =
        isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final asset = info.selectedAsset;
    final isDownloading = updateState.status == UpdateFlowStatus.downloading;
    final isInstalling = updateState.status == UpdateFlowStatus.installing;
    final isAwaitingPermission =
        updateState.status == UpdateFlowStatus.awaitingPermission;
    final isReadyToInstall =
        updateState.status == UpdateFlowStatus.readyToInstall;

    return PopScope(
      canPop: false,
      child: Material(
        color: bgColor,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.paddingLarge,
                vertical: AppConstants.paddingLarge,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(AppConstants.paddingLarge),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(AppConstants.radiusLarge),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 80 : 18),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand icon badge
                      Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.primary, AppColors.accent],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withAlpha(isDark ? 90 : 50),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.system_update_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      Text(
                        'Update Required',
                        textAlign: TextAlign.center,
                        style: AppTypography.titleLarge(textPrimary).copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'A newer version of ${AppConstants.appName} is available on GitHub. '
                        'Please update to continue using the app.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium(textSecondary),
                      ),
                      const SizedBox(height: 20),

                      // Version comparison pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: surfaceVariant,
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusMedium),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _VersionChip(
                              label: 'v${info.currentVersion}',
                              bgColor: isDark
                                  ? Colors.white.withAlpha(18)
                                  : Colors.black.withAlpha(12),
                              textColor: textSecondary,
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: textTertiary,
                              ),
                            ),
                            _VersionChip(
                              label: 'v${info.latestVersion}',
                              bgColor: AppColors.primary.withAlpha(isDark ? 55 : 28),
                              textColor: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primaryDark,
                              isBold: true,
                            ),
                          ],
                        ),
                      ),

                      if (asset != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          [
                            if (asset.abi != null) asset.abi!,
                            if (asset.sizeBytes > 0)
                              GitHubUpdateService.formatBytes(asset.sizeBytes),
                            'GitHub Release',
                          ].join(' • '),
                          textAlign: TextAlign.center,
                          style: AppTypography.labelSmall(textTertiary),
                        ),
                      ],

                      // Release notes box
                      if (info.releaseNotes.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          "What's New",
                          style: AppTypography.labelSmall(textSecondary).copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 160),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkBackground.withAlpha(140)
                                : AppColors.lightBackground,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusMedium),
                            border: Border.all(color: borderColor),
                          ),
                          child: SingleChildScrollView(
                            child: Text(
                              info.releaseNotes,
                              style: AppTypography.bodySmall(textSecondary).copyWith(
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],

                      // Status-specific info banners
                      if (isAwaitingPermission) ...[
                        const SizedBox(height: 16),
                        _StatusBanner(
                          icon: Icons.security_rounded,
                          color: AppColors.pinColor,
                          backgroundColor: AppColors.pinColor.withAlpha(isDark ? 35 : 20),
                          message:
                              'Allow ${AppConstants.appName} to install unknown apps in Settings, '
                              'then return here to complete the update.',
                        ),
                      ],

                      if (updateState.errorMessage != null) ...[
                        const SizedBox(height: 16),
                        _StatusBanner(
                          icon: Icons.error_outline_rounded,
                          color: AppColors.danger,
                          backgroundColor: AppColors.danger.withAlpha(isDark ? 35 : 18),
                          message: updateState.errorMessage!,
                        ),
                      ],

                      const SizedBox(height: 22),

                      // Download progress or primary CTA
                      if (isDownloading) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: updateState.downloadProgress,
                            minHeight: 8,
                            backgroundColor: surfaceVariant,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              updateState.totalBytes > 0
                                  ? '${GitHubUpdateService.formatBytes(updateState.receivedBytes)} / '
                                      '${GitHubUpdateService.formatBytes(updateState.totalBytes)}'
                                  : 'Downloading ${GitHubUpdateService.formatBytes(updateState.receivedBytes)}...',
                              style: AppTypography.bodySmall(textSecondary),
                            ),
                            if (updateState.downloadProgress != null)
                              Text(
                                '${(updateState.downloadProgress! * 100).round()}%',
                                style: AppTypography.bodySmall(textPrimary).copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: notifier.cancelDownload,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: BorderSide(color: borderColor),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                          child: Text(
                            'Cancel Download',
                            style: TextStyle(
                              color: textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ] else if (isInstalling) ...[
                        FilledButton(
                          onPressed: null,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text('Verifying & Preparing Installer...'),
                            ],
                          ),
                        ),
                      ] else if (isAwaitingPermission) ...[
                        FilledButton.icon(
                          onPressed: notifier.openInstallPermissionSettings,
                          icon: const Icon(Icons.settings_rounded, size: 19),
                          label: const Text('Open Install Settings'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: notifier.installDownloadedApk,
                          icon: const Icon(Icons.install_mobile_rounded, size: 18),
                          label: const Text('Retry Install'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: BorderSide(color: borderColor),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                        ),
                      ] else if (isReadyToInstall) ...[
                        FilledButton.icon(
                          onPressed: notifier.installDownloadedApk,
                          icon: const Icon(Icons.install_mobile_rounded, size: 19),
                          label: const Text('Install Update'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: notifier.startDownloadAndInstall,
                          child: const Text('Download Again'),
                        ),
                      ] else ...[
                        FilledButton.icon(
                          onPressed: asset != null
                              ? notifier.startDownloadAndInstall
                              : notifier.openReleasePageInBrowser,
                          icon: Icon(
                            asset != null
                                ? Icons.download_rounded
                                : Icons.open_in_new_rounded,
                            size: 20,
                          ),
                          label: Text(
                            asset != null
                                ? 'Download & Install Update'
                                : 'Download on GitHub',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppConstants.radiusMedium),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (asset != null) ...[
                            TextButton.icon(
                              onPressed: notifier.openReleasePageInBrowser,
                              icon: const Icon(Icons.open_in_new_rounded, size: 15),
                              label: const Text('Open on GitHub'),
                              style: TextButton.styleFrom(
                                foregroundColor: textSecondary,
                                textStyle: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text('•', style: TextStyle(color: textTertiary)),
                          ],
                          TextButton.icon(
                            onPressed: (isDownloading || isInstalling)
                                ? null
                                : () => notifier.checkForUpdates(manual: true),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Check Again'),
                            style: TextButton.styleFrom(
                              foregroundColor: textSecondary,
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
                      Text(
                        'Your notes, folders, voice recordings, and reminders stay safe during the update.',
                        textAlign: TextAlign.center,
                        style: AppTypography.labelSmall(textTertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionChip extends StatelessWidget {
  final String label;
  final Color bgColor;
  final Color textColor;
  final bool isBold;

  const _VersionChip({
    required this.label,
    required this.bgColor,
    required this.textColor,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final String message;

  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.backgroundColor,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppConstants.radiusMedium),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall(color).copyWith(
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
