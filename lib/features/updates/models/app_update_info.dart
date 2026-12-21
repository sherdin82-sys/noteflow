/// Pure-Dart semantic version representation for comparing installed and GitHub release versions.
class AppVersion implements Comparable<AppVersion> {
  final int major;
  final int minor;
  final int patch;
  final String? prerelease;

  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.prerelease,
  });

  /// Parses tags like `v1.8.1`, `1.8.1`, `1.8.1+31`, `2.0`, or `v1.9.0-beta.1`.
  /// Returns `null` if the string does not start with a valid numeric version.
  static AppVersion? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    var cleaned = trimmed;
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }

    // Strip build metadata (+31)
    final buildIndex = cleaned.indexOf('+');
    if (buildIndex != -1) {
      cleaned = cleaned.substring(0, buildIndex);
    }

    // Separate optional prerelease suffix (-beta.1)
    String? prerelease;
    final preIndex = cleaned.indexOf('-');
    if (preIndex != -1) {
      final pre = cleaned.substring(preIndex + 1).trim();
      prerelease = pre.isEmpty ? null : pre;
      cleaned = cleaned.substring(0, preIndex);
    }

    final parts = cleaned.split('.');
    if (parts.isEmpty || parts.length > 3) return null;

    final major = int.tryParse(parts[0]);
    final minor = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    final patch = parts.length > 2 ? int.tryParse(parts[2]) : 0;

    if (major == null || minor == null || patch == null) return null;
    if (major < 0 || minor < 0 || patch < 0) return null;

    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      prerelease: prerelease,
    );
  }

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // Stable release is newer than a prerelease of the same numeric version.
    final thisPre = prerelease;
    final otherPre = other.prerelease;
    if (thisPre == null && otherPre == null) return 0;
    if (thisPre == null) return 1;
    if (otherPre == null) return -1;

    return _comparePrerelease(thisPre, otherPre);
  }

  static int _comparePrerelease(String a, String b) {
    final aParts = a.split('.');
    final bParts = b.split('.');
    final minLen = aParts.length < bParts.length ? aParts.length : bParts.length;

    for (var i = 0; i < minLen; i++) {
      final aPart = aParts[i];
      final bPart = bParts[i];
      if (aPart == bPart) continue;

      final aNum = int.tryParse(aPart);
      final bNum = int.tryParse(bPart);
      if (aNum != null && bNum != null) {
        return aNum.compareTo(bNum);
      }
      if (aNum != null) return -1;
      if (bNum != null) return 1;
      return aPart.compareTo(bPart);
    }

    return aParts.length.compareTo(bParts.length);
  }

  bool isNewerThan(AppVersion other) => compareTo(other) > 0;

  @override
  String toString() {
    final base = '$major.$minor.$patch';
    return prerelease == null ? base : '$base-$prerelease';
  }
}

class UpdateAsset {
  final String name;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256Digest;
  final String contentType;
  final String? abi;

  const UpdateAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256Digest,
    this.contentType = 'application/vnd.android.package-archive',
    this.abi,
  });

  bool get isUniversalApk => abi == null;
}

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseName;
  final String releaseNotes;
  final String htmlUrl;
  final DateTime? publishedAt;
  final UpdateAsset? selectedAsset;
  final bool isUpdateAvailable;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseName,
    required this.releaseNotes,
    required this.htmlUrl,
    this.publishedAt,
    this.selectedAsset,
    required this.isUpdateAvailable,
  });
}

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  error,
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final AppUpdateInfo? updateInfo;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.status,
    this.updateInfo,
    this.errorMessage,
  });

  factory UpdateCheckResult.upToDate(AppUpdateInfo info) {
    return UpdateCheckResult(
      status: UpdateCheckStatus.upToDate,
      updateInfo: info,
    );
  }

  factory UpdateCheckResult.updateAvailable(AppUpdateInfo info) {
    return UpdateCheckResult(
      status: UpdateCheckStatus.updateAvailable,
      updateInfo: info,
    );
  }

  factory UpdateCheckResult.error(String message) {
    return UpdateCheckResult(
      status: UpdateCheckStatus.error,
      errorMessage: message,
    );
  }

  bool get isUpdateAvailable =>
      status == UpdateCheckStatus.updateAvailable && updateInfo != null;
}

class UpdateDownloadCancelledException implements Exception {
  const UpdateDownloadCancelledException();

  @override
  String toString() => 'Update download cancelled';
}
