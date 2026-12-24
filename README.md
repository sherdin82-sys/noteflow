# NoteFlow

**An offline-first Android notes app built with Flutter and native Kotlin.**

NoteFlow brings rich-text notes, checklists, voice recordings, attachments, reminders, and local backup/restore together in one focused workspace. It is designed to keep your notes available on-device, with Android-native scheduling for reminders and a GitHub Releases-based APK update flow.

<p align="center">
  <a href="https://github.com/sherdin82-sys/noteflow/releases/latest"><strong>Download the latest release</strong></a>
  ·
  <a href="https://github.com/sherdin82-sys/noteflow/releases">All releases</a>
  ·
  <a href="https://github.com/sherdin82-sys/noteflow/issues">Report an issue</a>
</p>

![Platform](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-%E2%89%A53.22-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%E2%89%A53.3-0175C2?logo=dart&logoColor=white)
![Version](https://img.shields.io/badge/version-1.9.0-blue)
![License](https://img.shields.io/badge/license-MIT-green)

---

## Table of contents

- [Highlights](#highlights)
- [Screens and capabilities](#screens-and-capabilities)
- [Technology stack](#technology-stack)
- [Architecture](#architecture)
- [Local data and privacy](#local-data-and-privacy)
- [Download and install](#download-and-install)
- [Build from source](#build-from-source)
- [Run checks](#run-checks)
- [GitHub Actions and releases](#github-actions-and-releases)
- [Project structure](#project-structure)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

## Highlights

- **Offline-first workflow** — create and manage notes without requiring an account or a network connection.
- **Multiple note formats** — rich-text notes, interactive checklists, and voice-note sessions.
- **Organized workspace** — folders, tags, favorites, archive, search, and filtering.
- **Native reminders** — Android AlarmManager and notification receivers handle scheduled reminders and notification actions.
- **Attachments** — attach and preview files associated with notes.
- **Backup and restore** — export and restore NoteFlow backup archives with recovery safeguards.
- **Light and dark themes** — Material 3-based Flutter interface.
- **In-app update flow** — checks GitHub Releases and selects a compatible APK for the device ABI.

## Screens and capabilities

| Area | Capabilities |
| --- | --- |
| Notes | Create, edit, autosave, search, favorite, archive, and filter notes |
| Rich-text editor | Formatting and rich-text content powered by Flutter Quill |
| Checklists | Interactive checklist items with completion state |
| Voice notes | Record voice notes, manage multiple recordings, and play them back |
| Folders and tags | Organize notes with folders, tags, and filters |
| Attachments | Add, preview, and manage note attachments |
| Reminders | Schedule one-time or recurring reminders and act from notifications |
| Backup and restore | Create, inspect, export, and restore NoteFlow backup archives |
| Appearance | Light and dark themes |
| Updates | Check for published GitHub releases and download a compatible APK |

## Technology stack

| Component | Implementation |
| --- | --- |
| Application framework | Flutter |
| Language | Dart |
| Android native layer | Kotlin |
| State management | Riverpod |
| UI | Material 3, Flutter Quill |
| Local runtime persistence | App-private JSON file storage through `LocalNoteRepository` |
| Reactive data access | Repository interfaces and Dart broadcast streams |
| Reminder scheduling | Android AlarmManager and native notification receivers |
| Audio | `record` and `audioplayers` |
| Packaging | Android Gradle Plugin / Gradle |
| CI and release automation | GitHub Actions |

> **Persistence clarification:** Drift/SQLite dependencies and schema definitions exist in the repository, but they are not the active runtime source of truth. The current application initializes `LocalNoteRepository`, which serializes application data to `noteflow_data.json` in the app's documents directory. Do not assume that the app currently stores notes in SQLite.

## Architecture

The codebase is organized around feature modules, shared domain models, core services, and a repository boundary.

- **Presentation:** Flutter screens and widgets grouped by feature.
- **State management:** Riverpod providers expose repository data and feature state to the UI.
- **Domain models:** Shared entities represent notes, folders, tags, reminders, attachments, and voice recordings.
- **Repository:** `NoteRepository` defines the data contract; `LocalNoteRepository` is the active implementation.
- **Native Android integration:** Kotlin platform-channel code handles reminder scheduling, notification actions, boot recovery, and update-related native operations.

### Runtime data flow

1. The app initializes `LocalNoteRepository` during startup.
2. The repository loads the local JSON data file and maintains in-memory collections.
3. Changes are persisted to app-private storage and published to Riverpod consumers through streams.
4. Attachments and voice recordings are stored as files in dedicated app-private directories; their metadata is associated with notes.
5. Native reminder actions are passed back to Flutter through the reminder bridge and coordinated with repository/service logic.

### Android configuration

- Application ID: `com.noteflow.app`
- Minimum Android SDK: API 24
- Compile SDK: 36
- Target SDK: 36
- Java compatibility: 17
- Flutter constraint: `>=3.22.0`
- Dart SDK constraint: `>=3.3.0 <4.0.0`

## Local data and privacy

NoteFlow's current runtime data repository is local to the Android installation. The repository does not configure a cloud account or cloud-sync backend.

- Main data file: `<app documents directory>/noteflow_data.json`
- Attachments: app-private `attachments/` directory, organized by note
- Voice recordings: app-private `voice_notes/` directory, organized by voice note
- Backups: user-exportable NoteFlow backup archives

The repository includes backup, restore, validation, and recovery logic. Keep independent backups of important information; uninstalling the app or clearing its app data can remove locally stored notes and media. Do not manually edit the internal JSON file or move attachment files while the app is running.

## Download and install

Download the APKs from the [latest GitHub Release](https://github.com/sherdin82-sys/noteflow/releases/latest).

The release workflow publishes ABI-specific APKs:

| APK | Intended devices |
| --- | --- |
| `app-arm64-v8a-release.apk` | Most modern 64-bit ARM Android devices |
| `app-armeabi-v7a-release.apk` | 32-bit ARM Android devices |
| `app-x86_64-release.apk` | 64-bit x86 Android devices and compatible emulators |

Choose the APK matching your device architecture. Android may ask you to allow installation from the browser or file manager used to open the APK.

**Release integrity:** CI verifies release APK signatures against the project's configured production certificate fingerprint before publishing artifacts. Install updates from the official repository releases and do not install APKs from untrusted mirrors.

## Build from source

### Prerequisites

Install and configure:

- Flutter SDK **3.22 or later** on the stable channel
- Dart SDK **3.3 or later** (included with Flutter)
- Android SDK with Android platform/build tools for API 36
- Java Development Kit (JDK) 17
- Git

Verify your environment:

```bash
flutter doctor -v
java -version
```

### Clone and prepare

```bash
git clone https://github.com/sherdin82-sys/noteflow.git
cd noteflow

flutter pub get
```

### Run on a connected Android device or emulator

```bash
flutter devices
flutter run
```

### Build a debug APK

```bash
flutter build apk --debug
```

Output:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

### Build release APKs

A release build must use the permanent release signing key. The Android Gradle configuration accepts signing values from environment variables or a local `android/key.properties` file.

For a local release build, provide these environment variables securely in your shell:

- `NOTE_FLOW_KEYSTORE_PATH`
- `NOTE_FLOW_KEYSTORE_PASSWORD`
- `NOTE_FLOW_KEY_ALIAS`
- `NOTE_FLOW_KEY_PASSWORD`

Then run:

```bash
flutter build apk --release --split-per-abi
```

Generated APKs are written to:

```text
build/app/outputs/flutter-apk/
```

**Signing safety:** Never commit a keystore, passwords, signing properties, or encoded signing secrets. Keep the production keystore backed up securely. A different signing key will prevent users from installing an update over an existing signed installation.

## Run checks

Install dependencies first:

```bash
flutter pub get
```

Run static analysis:

```bash
flutter analyze --no-fatal-infos
```

Run the project's core verification suite:

```bash
dart run test/unit/noteflow_core_test.dart
```

The same analyzer and core test commands are part of the repository's Android APK GitHub Actions workflow. The test file currently reports **712 assertions across 44 suites** in the repository's recorded verification output; rerun the command on your checkout to verify the current state.

## GitHub Actions and releases

The workflow is defined in [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml).

It is configured to run for pushes and pull requests targeting `main` or `master`, version tags matching `v*`, and manual dispatch. The workflow:

1. Checks out the source.
2. Sets up JDK 17 and Flutter stable.
3. Fetches dependencies and applies the repository's plugin compatibility patch.
4. Runs Flutter analysis and the core verification suite.
5. Decodes the signing keystore from GitHub Actions secrets.
6. Builds split-per-ABI release APKs.
7. Verifies each APK with `apksigner` against the expected production certificate fingerprint.
8. Uploads APK artifacts and publishes a GitHub Release when the run is triggered by a version tag.

### Required GitHub Actions secrets

Configure these repository secrets before expecting a signed release build to succeed:

| Secret | Purpose |
| --- | --- |
| `NOTE_FLOW_KEYSTORE_BASE64` | Base64-encoded production keystore |
| `NOTE_FLOW_KEYSTORE_PASSWORD` | Keystore password |
| `NOTE_FLOW_KEY_ALIAS` | Signing key alias |
| `NOTE_FLOW_KEY_PASSWORD` | Signing key password |

Never place secret values in source code, README files, issue reports, or workflow logs.

### Publish a release

After the required checks pass and the production signing secrets are configured, publish a version tag:

```bash
git tag vX.Y.Z
git push origin vX.Y.Z
```

The tag triggers the workflow's release build and GitHub Release publishing step. Use the project's established versioning policy and update the version in `pubspec.yaml` before creating a release tag.

## Project structure

```text
noteflow/
├── .github/
│   └── workflows/
│       └── build-apk.yml
├── android/
│   └── app/src/main/
│       └── kotlin/com/noteflow/app/
│           ├── reminders/
│           └── updates/
├── lib/
│   ├── core/
│   │   ├── database/
│   │   ├── theme/
│   │   └── utils/
│   ├── features/
│   │   ├── archive/
│   │   ├── attachments/
│   │   ├── backup/
│   │   ├── editor/
│   │   ├── folders/
│   │   ├── home/
│   │   ├── reminders/
│   │   ├── tags/
│   │   ├── updates/
│   │   └── voice_notes/
│   ├── shared/
│   │   ├── models/
│   │   └── widgets/
│   └── main.dart
├── test/
│   └── unit/
│       └── noteflow_core_test.dart
├── scripts/
│   └── patch_plugins.py
├── pubspec.yaml
└── README.md
```

## Troubleshooting

**Flutter or Android toolchain errors**

```bash
flutter doctor -v
flutter clean
flutter pub get
```

Then retry the relevant build or test command.

**Release build fails because signing credentials are missing**

A CI release build intentionally fails when the production keystore or required signing values are unavailable. Confirm that all four GitHub Actions secrets are configured and that the keystore matches the expected production signing certificate. Do not generate a replacement key for an existing app release.

**A device cannot install an APK**

Confirm that you downloaded the APK for the device's supported ABI and that Android permits installation from the app used to open the file. For upgrade failures, verify that the APK is signed with the same production key as the installed version.

**Reminder delivery differs across devices**

Android manufacturers may apply battery optimization or background restrictions. Review the device's notification and alarm permissions/settings if reminders are delayed or suppressed.

## Contributing

Bug reports and focused improvements are welcome.

1. Check existing issues before opening a new one.
2. Include the Android version, device model, app version, and reproducible steps when reporting a bug.
3. Never attach private notes, personal recordings, backup archives, signing files, or other sensitive user data to an issue.
4. Keep changes scoped and add regression coverage for behavior changes.
5. Run `flutter analyze --no-fatal-infos` and `dart run test/unit/noteflow_core_test.dart` before submitting a pull request.

Please preserve the offline-first data model, native reminder integration, backup compatibility, and production signing identity when working on the project.

## License

This project is licensed under the **MIT License**. You may use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the software, subject to the conditions in the [`LICENSE`](LICENSE) file. The license includes the standard MIT warranty disclaimer and limitation of liability.
