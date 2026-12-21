import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/app_update_info.dart';

class GitHubUpdateService {
  static const String repoOwner = 'sherdin82-sys';
  static const String repoName = 'noteflow';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';
  static const String releasesPageUrl =
      'https://github.com/$repoOwner/$repoName/releases/latest';

  static const Duration defaultTimeout = Duration(seconds: 10);
  static const int _maxRedirects = 5;

  static const List<String> _knownAbis = [
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'x86',
  ];

  final String apiUrl;
  final Duration timeout;

  const GitHubUpdateService({
    this.apiUrl = latestReleaseApiUrl,
    this.timeout = defaultTimeout,
  });

  /// Validates that an update API, download, or release page URL uses HTTPS
  /// and points to an official GitHub domain.
  static bool isAllowedUpdateUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    return host == 'github.com' ||
        host == 'api.github.com' ||
        host.endsWith('.githubusercontent.com');
  }

  /// Extracts a safe APK filename free of path separators or traversal tokens.
  static String sanitizeApkFileName(String rawName) {
    final trimmed = rawName.trim();
    final base = trimmed.split(RegExp(r'[/\\]')).last;
    var cleaned = base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    cleaned = cleaned.replaceAll('..', '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '_') {
      return 'noteflow-update.apk';
    }
    if (!cleaned.toLowerCase().endsWith('.apk')) {
      cleaned = '$cleaned.apk';
    }
    return cleaned;
  }

  /// Detects an Android ABI identifier embedded in a split-APK filename.
  static String? detectAbiFromAssetName(String assetName) {
    final lower = assetName.toLowerCase();
    for (final abi in _knownAbis) {
      if (lower.contains(abi)) {
        return abi;
      }
    }
    return null;
  }

  /// Selects the best APK asset for the device's ordered list of supported ABIs.
  /// Prefers exact ABI matches in device priority order, then falls back to a universal APK.
  static UpdateAsset? selectBestApkAsset(
    List<UpdateAsset> assets,
    List<String> supportedAbis,
  ) {
    if (assets.isEmpty) return null;

    // 1. Exact ABI match in device preference order
    for (final rawAbi in supportedAbis) {
      final abi = rawAbi.trim().toLowerCase();
      if (abi.isEmpty) continue;
      for (final asset in assets) {
        if (asset.abi?.toLowerCase() == abi) {
          return asset;
        }
      }
    }

    // 2. Universal APK (no ABI qualifier in filename)
    for (final asset in assets) {
      if (asset.isUniversalApk) {
        return asset;
      }
    }

    return null;
  }

  /// Normalizes a GitHub asset digest like `sha256:abcdef...` to lowercase hex.
  static String? normalizeSha256Digest(String? rawDigest) {
    if (rawDigest == null) return null;
    final trimmed = rawDigest.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    final hex = trimmed.startsWith('sha256:') ? trimmed.substring(7) : trimmed;
    final isValidHex = RegExp(r'^[0-9a-f]{64}$').hasMatch(hex);
    return isValidHex ? hex : null;
  }

  /// Formats a byte count into a compact human-readable label (e.g. `24.9 MB`).
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;

    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(2)} GB';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    }
    if (bytes >= kb) {
      return '${(bytes / kb).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  /// Parses the JSON payload returned by GitHub's `/releases/latest` endpoint.
  static UpdateCheckResult parseLatestReleaseJson({
    required String jsonBody,
    required String currentVersion,
    required List<String> supportedAbis,
    bool Function(String url)? urlValidator,
  }) {
    final validator = urlValidator ?? isAllowedUpdateUrl;

    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(jsonBody);
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult.error('Unexpected response format from GitHub.');
      }
      data = decoded;
    } catch (_) {
      return UpdateCheckResult.error('Failed to parse update data from GitHub.');
    }

    if (data['draft'] == true || data['prerelease'] == true) {
      return UpdateCheckResult.error('Latest GitHub release is not a stable release.');
    }

    final tagName = (data['tag_name'] as String?)?.trim() ?? '';
    final parsedLatest = AppVersion.tryParse(tagName);
    final parsedCurrent = AppVersion.tryParse(currentVersion);

    if (parsedLatest == null) {
      return UpdateCheckResult.error('Release tag "$tagName" is not a valid version.');
    }
    if (parsedCurrent == null) {
      return UpdateCheckResult.error('Installed version "$currentVersion" is invalid.');
    }

    final rawHtmlUrl = (data['html_url'] as String?)?.trim() ?? '';
    final htmlUrl = validator(rawHtmlUrl) ? rawHtmlUrl : releasesPageUrl;

    final rawReleaseName = (data['name'] as String?)?.trim();
    final releaseName =
        (rawReleaseName != null && rawReleaseName.isNotEmpty) ? rawReleaseName : tagName;
    final releaseNotes = (data['body'] as String?)?.trim() ?? '';

    DateTime? publishedAt;
    final rawPublished = data['published_at'] as String?;
    if (rawPublished != null && rawPublished.isNotEmpty) {
      publishedAt = DateTime.tryParse(rawPublished);
    }

    final apkAssets = <UpdateAsset>[];
    final rawAssets = data['assets'];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is! Map) continue;
        final name = (item['name'] as String?)?.trim() ?? '';
        if (!name.toLowerCase().endsWith('.apk')) continue;

        final downloadUrl = (item['browser_download_url'] as String?)?.trim() ?? '';
        if (!validator(downloadUrl)) continue;

        final sizeBytes = (item['size'] as num?)?.toInt() ?? 0;
        final contentType = (item['content_type'] as String?)?.trim() ??
            'application/vnd.android.package-archive';
        final sha256Digest = normalizeSha256Digest(item['digest'] as String?);
        final abi = detectAbiFromAssetName(name);

        apkAssets.add(
          UpdateAsset(
            name: name,
            downloadUrl: downloadUrl,
            sizeBytes: sizeBytes,
            sha256Digest: sha256Digest,
            contentType: contentType,
            abi: abi,
          ),
        );
      }
    }

    final isNewer = parsedLatest.isNewerThan(parsedCurrent);
    final selectedAsset = selectBestApkAsset(apkAssets, supportedAbis);

    final info = AppUpdateInfo(
      currentVersion: parsedCurrent.toString(),
      latestVersion: parsedLatest.toString(),
      tagName: tagName,
      releaseName: releaseName,
      releaseNotes: releaseNotes,
      htmlUrl: htmlUrl,
      publishedAt: publishedAt,
      selectedAsset: selectedAsset,
      isUpdateAvailable: isNewer,
    );

    return isNewer
        ? UpdateCheckResult.updateAvailable(info)
        : UpdateCheckResult.upToDate(info);
  }

  /// Checks GitHub Releases API for a newer stable version of NoteFlow.
  /// Never throws; returns `UpdateCheckResult.error` on network or API issues.
  Future<UpdateCheckResult> checkForUpdate({
    required String currentVersion,
    List<String> supportedAbis = const ['arm64-v8a'],
    bool Function(String url)? urlValidator,
  }) async {
    final validator = urlValidator ?? isAllowedUpdateUrl;
    if (!validator(apiUrl)) {
      return UpdateCheckResult.error('Invalid update API URL.');
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri.parse(apiUrl)).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'NoteFlow-App/$currentVersion');
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');

      final response = await request.close().timeout(timeout);
      if (response.statusCode == HttpStatus.notFound) {
        return UpdateCheckResult.error('No published releases found on GitHub.');
      }
      if (response.statusCode == HttpStatus.forbidden) {
        final remaining = response.headers.value('x-ratelimit-remaining');
        if (remaining == '0') {
          return UpdateCheckResult.error('GitHub rate limit reached. Please try again later.');
        }
        return UpdateCheckResult.error('GitHub rejected the update check (HTTP 403).');
      }
      if (response.statusCode != HttpStatus.ok) {
        return UpdateCheckResult.error('Update check failed (HTTP ${response.statusCode}).');
      }

      final body = await response.transform(utf8.decoder).join().timeout(timeout);
      return parseLatestReleaseJson(
        jsonBody: body,
        currentVersion: currentVersion,
        supportedAbis: supportedAbis,
        urlValidator: validator,
      );
    } on SocketException {
      return UpdateCheckResult.error('No internet connection.');
    } on TimeoutException {
      return UpdateCheckResult.error('Update check timed out.');
    } on HttpException catch (e) {
      return UpdateCheckResult.error('Network error: ${e.message}');
    } catch (_) {
      return UpdateCheckResult.error('Unable to check for updates right now.');
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads the specified APK asset into [destinationDir] using a temporary `.part` file.
  /// Manually validates every redirect target against [urlValidator] (defaulting to GitHub HTTPS hosts).
  Future<String> downloadApk({
    required UpdateAsset asset,
    required String destinationDir,
    required String userAgentVersion,
    void Function(int receivedBytes, int totalBytes)? onProgress,
    bool Function()? isCancelled,
    bool Function(String url)? urlValidator,
  }) async {
    final validator = urlValidator ?? isAllowedUpdateUrl;

    final dir = Directory(destinationDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    final safeName = sanitizeApkFileName(asset.name);
    final finalFile = File('${dir.path}${Platform.pathSeparator}$safeName');
    final partFile = File('${finalFile.path}.part');

    if (partFile.existsSync()) {
      partFile.deleteSync();
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      var currentUrl = asset.downloadUrl;
      HttpClientResponse? response;

      for (var redirectCount = 0; redirectCount <= _maxRedirects; redirectCount++) {
        if (isCancelled?.call() == true) {
          throw const UpdateDownloadCancelledException();
        }
        if (!validator(currentUrl)) {
          throw const HttpException('Blocked untrusted update download URL.');
        }

        final uri = Uri.parse(currentUrl);
        final request = await client.getUrl(uri).timeout(const Duration(seconds: 15));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, 'NoteFlow-App/$userAgentVersion');

        final res = await request.close().timeout(const Duration(seconds: 20));
        final isRedirect = res.statusCode == HttpStatus.movedPermanently ||
            res.statusCode == HttpStatus.found ||
            res.statusCode == HttpStatus.movedTemporarily ||
            res.statusCode == HttpStatus.seeOther ||
            res.statusCode == HttpStatus.temporaryRedirect ||
            res.statusCode == HttpStatus.permanentRedirect;

        if (isRedirect) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await res.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw const HttpException('Redirect response missing Location header.');
          }
          currentUrl = uri.resolve(location.trim()).toString();
          continue;
        }

        response = res;
        break;
      }

      if (response == null) {
        throw const HttpException('Too many redirects while downloading update.');
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('Download failed (HTTP ${response.statusCode}).');
      }

      final totalBytes =
          response.contentLength > 0 ? response.contentLength : asset.sizeBytes;
      var receivedBytes = 0;

      sink = partFile.openWrite();
      onProgress?.call(0, totalBytes);

      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (isCancelled?.call() == true) {
          throw const UpdateDownloadCancelledException();
        }
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(receivedBytes, totalBytes);
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (receivedBytes <= 0) {
        throw const HttpException('Downloaded update file is empty.');
      }
      if (totalBytes > 0 && receivedBytes != totalBytes) {
        throw const HttpException('Downloaded update file is incomplete.');
      }

      if (finalFile.existsSync()) {
        finalFile.deleteSync();
      }
      await partFile.rename(finalFile.path);
      return finalFile.path;
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (partFile.existsSync()) {
          partFile.deleteSync();
        }
      } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}
