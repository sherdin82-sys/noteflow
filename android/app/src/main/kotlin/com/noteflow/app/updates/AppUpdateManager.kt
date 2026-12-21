package com.noteflow.app.updates

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest

object AppUpdateManager {
    private const val UPDATES_SUBDIR = "updates"
    private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    private const val MAX_CACHED_APK_AGE_MS = 24 * 60 * 60 * 1000L // 24 hours

    sealed class InstallResult {
        object Launched : InstallResult()
        object PermissionRequired : InstallResult()
        data class Error(val code: String, val message: String) : InstallResult()
    }

    fun getUpdatesCacheDir(context: Context): File {
        val dir = File(context.cacheDir, UPDATES_SUBDIR)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return dir
    }

    fun getInstalledAppInfo(context: Context): Map<String, Any> {
        val pkgInfo = getOwnPackageInfo(context)
        val versionName = pkgInfo.versionName ?: "0.0.0"
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkgInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            pkgInfo.versionCode.toLong()
        }

        return mapOf(
            "versionName" to versionName,
            "versionCode" to versionCode,
            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
            "updatesDir" to getUpdatesCacheDir(context).absolutePath,
            "canInstallPackages" to canInstallPackages(context)
        )
    }

    fun getInstalledVersionName(context: Context): String {
        return getOwnPackageInfo(context).versionName ?: "0.0.0"
    }

    private fun getOwnPackageInfo(context: Context): PackageInfo {
        val pm = context.packageManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0)
        }
    }

    private fun getArchivePackageInfo(context: Context, apkPath: String): PackageInfo? {
        val pm = context.packageManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(apkPath, PackageManager.PackageInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageArchiveInfo(apkPath, 0)
        }
    }

    fun canInstallPackages(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    fun openInstallPermissionSettings(activity: Activity): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                data = Uri.parse("package:${activity.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } else {
            true
        }
    }

    fun openHttpsUrl(context: Context, rawUrl: String): Boolean {
        val trimmed = rawUrl.trim()
        val uri = Uri.parse(trimmed)
        if (!"https".equals(uri.scheme, ignoreCase = true) || uri.host.isNullOrBlank()) {
            return false
        }
        val intent = Intent(Intent.ACTION_VIEW, uri).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        return true
    }

    fun pruneUpdatesCache(context: Context, maxAgeMs: Long = MAX_CACHED_APK_AGE_MS) {
        val dir = File(context.cacheDir, UPDATES_SUBDIR)
        if (!dir.exists() || !dir.isDirectory) return

        val now = System.currentTimeMillis()
        dir.listFiles()?.forEach { file ->
            if (file.isFile && (now - file.lastModified() > maxAgeMs || file.name.endsWith(".part"))) {
                file.delete()
            }
        }
    }

    fun clearUpdatesCache(context: Context) {
        val dir = File(context.cacheDir, UPDATES_SUBDIR)
        if (!dir.exists() || !dir.isDirectory) return

        dir.listFiles()?.forEach { file ->
            if (file.isFile) {
                file.delete()
            }
        }
    }

    fun verifyAndInstallApk(
        context: Context,
        filePath: String,
        expectedSha256: String?
    ): InstallResult {
        val updatesDir = getUpdatesCacheDir(context).canonicalFile
        val apkFile = File(filePath).canonicalFile

        if (!apkFile.path.startsWith(updatesDir.path + File.separator)) {
            return InstallResult.Error(
                "SECURITY_VIOLATION",
                "Update file path must reside inside the app updates cache directory."
            )
        }
        if (!apkFile.exists() || !apkFile.isFile || apkFile.length() <= 0L) {
            return InstallResult.Error(
                "FILE_NOT_FOUND",
                "Downloaded update APK file was not found or is empty."
            )
        }
        if (!apkFile.name.endsWith(".apk", ignoreCase = true)) {
            return InstallResult.Error(
                "INVALID_APK",
                "Downloaded file is not a valid APK."
            )
        }

        // Verify optional SHA-256 digest from GitHub Releases API
        val normalizedExpected = expectedSha256
            ?.trim()
            ?.removePrefix("sha256:")
            ?.removePrefix("SHA256:")
            ?.lowercase()
        if (!normalizedExpected.isNullOrEmpty()) {
            val actualHash = try {
                computeSha256(apkFile)
            } catch (e: Exception) {
                return InstallResult.Error(
                    "HASH_ERROR",
                    "Failed to verify downloaded APK integrity: ${e.message}"
                )
            }
            if (actualHash != normalizedExpected) {
                apkFile.delete()
                return InstallResult.Error(
                    "HASH_MISMATCH",
                    "Downloaded APK failed SHA-256 integrity verification. Please retry."
                )
            }
        }

        // Verify APK archive structure and matching package ID
        val archiveInfo = try {
            getArchivePackageInfo(context, apkFile.path)
        } catch (_: Exception) {
            null
        }
        if (archiveInfo == null || archiveInfo.packageName != context.packageName) {
            apkFile.delete()
            return InstallResult.Error(
                "INVALID_APK",
                "Downloaded file is not a valid NoteFlow update package."
            )
        }

        // Check Android 8+ "Install unknown apps" permission before launching installer
        if (!canInstallPackages(context)) {
            return InstallResult.PermissionRequired
        }

        return try {
            val apkUri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                apkFile
            )
            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(apkUri, APK_MIME_TYPE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(installIntent)
            InstallResult.Launched
        } catch (e: Exception) {
            InstallResult.Error(
                "INSTALL_FAILED",
                "Failed to launch Android installer: ${e.message}"
            )
        }
    }

    private fun computeSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(8192)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
