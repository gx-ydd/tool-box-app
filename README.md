English | [简体中文](README_CN.md)

# ToolBox

> Order in work, method in life.

ToolBox is a **local-first** personal productivity and utility app built with Flutter.
It combines task management, a knowledge base, IT asset tracking, security tools and a
developer/network toolbox in a single offline-capable application. Tasks, execution
records, chat history, assets and knowledge documents are stored in a local SQLite
database on the device. No account, no sign-up, no first-party backend.

- **Version:** `3.4.1` — Security hardening and i18n completion
- **Application ID / Bundle ID:** `io.github.zgx.toolbox`
- **Dart package name:** `zodiac` (kept for source compatibility, see
  [Package migration](#package-migration))
- **License:** [MIT](LICENSE)

## Table of contents

1. [Features](#features)
2. [Supported platforms](#supported-platforms)
3. [Architecture](#architecture)
4. [Technology stack](#technology-stack)
5. [Project structure](#project-structure)
6. [Getting started](#getting-started)
7. [Android build](#android-build)
8. [iOS build](#ios-build)
9. [AI service configuration](#ai-service-configuration)
10. [Privacy and security](#privacy-and-security)
11. [Internationalization](#internationalization)
12. [Package migration](#package-migration)
13. [Known limitations](#known-limitations)
14. [Development conventions](#development-conventions)
15. [Contributing](#contributing)
16. [License](#license)

## Features

### Tasks and reminders

- Create, edit and delete tasks with title, description, category, reminder time and
  repeat rule (none / weekly / monthly).
- 19 built-in operations categories (SSL certificate renewal, server / domain / cloud
  resource / software license renewal, server and database inspection, backup
  verification, restore drill, patching, vulnerability scan, permission audit,
  credential rotation, log and disk cleanup, network inspection, application health
  check, capacity review, disaster recovery drill, other). Each category carries an
  icon, a color and a default reminder policy.
- Pending tasks are grouped by natural day with collapsible groups plus
  "expand all / collapse all".
- Snooze options (10 minutes, 1 hour, 1 week, 1 month, 3 months) and system local
  notifications with in-notification actions.
- "Create next task" and "Complete and create next task" for recurring ad-hoc work.
- An all-tasks page with search, category / status / date-range / repeat filters and
  pagination.

### IT assets

- Asset inventory with expiry tracking and renewal reminders.
- On-device OCR for console screenshots (ML Kit text recognition, Chinese model).
- Optional AI-assisted structuring of the recognized text. The image itself never
  leaves the device.

### Knowledge base

- Hierarchical categories (up to 5 levels), Markdown documents, tags and favorites.
- Document version history, drafts and attachments.
- Full-text search; AI access to a document is opt-in per document.

### Security tools

- TOTP authenticator (MFA) with QR import, categories, shared countdown, unlocking via
  device biometrics, automatic lock on background/idle and a separate encrypted backup.
- Password generator, hash calculator (MD5 / SHA1 / SHA256 / SHA512) and QR tools.

### Developer and network tools

- JSON formatter, Base64 codec, URL codec, UUID generator, timestamp converter,
  Cron parser, JWT decoder and regex tester.
- DNS lookup, SSL/TLS certificate check, HTTP status check, TCP port check and IPv4
  subnet calculator.

### AI assistant

- Works with any OpenAI-compatible Chat Completions endpoint (configurable base URL,
  API key, model, temperature, max tokens, streaming).
- Read-only tools for local task queries.
- Write operations go through a `prepare_*` plan: the model proposes a structured
  change, the user confirms it in a native confirmation card, and only then is the
  database written. Plans expire after 30 minutes and are rejected if the target record
  changed in the meantime.

### App-wide

- Light / dark / system theme, Material 3 design with color + icon + text status cues.
- Languages: English and Simplified Chinese, following the system language by default.
- Global data-change notification so every list refreshes from SQLite after any write.

## Supported platforms

| Platform | Status |
| --- | --- |
| Android | Supported (minSdk 24, compileSdk 37) |
| iOS | Supported (iOS 15.5+ per ML Kit requirement) |
| Web / desktop | Not supported (`sqflite` and local notifications are mobile-only) |

The repository does not include screenshots or a brand logo asset; the launcher icon is
the generated Flutter template icon.

## Architecture

```text
Presentation → Domain → Data
      ↘ App (wiring) ↙
        Core (infrastructure, no business pages)
```

- Presentation never opens the database directly, never writes SQL, and never keeps a
  `BuildContext` inside a domain service.
- Every piece of business data has exactly one source of truth (task state = SQLite).
- Security-sensitive code lives in `core/security` and `features/authenticator`. All AI
  traffic passes a single funnel: `OpenAiClient` with `AiOutboundGuard`.
- These rules are enforced by `test/architecture_guard_test.dart`.

Further reading: [docs/MODULE_INDEX.md](docs/MODULE_INDEX.md),
[ARCHITECTURE.md](ARCHITECTURE.md), [DATABASE.md](DATABASE.md),
[SECURITY.md](SECURITY.md), [NOTIFICATION.md](NOTIFICATION.md), [OCR.md](OCR.md),
[AI_ASSISTANT.md](AI_ASSISTANT.md), [BACKUP.md](BACKUP.md), [MFA.md](MFA.md),
[KNOWLEDGE_BASE.md](KNOWLEDGE_BASE.md).

## Technology stack

| Concern | Choice |
| --- | --- |
| Framework | Flutter 3.44.x / Dart 3.12.x |
| UI | Material 3 |
| State management | `flutter_riverpod` 3.x (`Notifier` + immutable state) |
| Routing | `go_router` 18 (`StatefulShellRoute.indexedStack`, three tabs) |
| Database | `sqflite` (hand-written `toMap` / `fromMap`, schema v7) |
| Local notifications | `flutter_local_notifications` + `timezone` / `flutter_timezone` |
| HTTP (AI only) | `dio` with SSE parsing |
| Preferences / secrets | `shared_preferences` / `flutter_secure_storage` |
| OCR / barcode | `google_mlkit_text_recognition`, `google_mlkit_barcode_scanning` |
| Images | `image_picker` / `image_cropper` / `image` |
| i18n | `flutter_localizations` + `intl` + `gen_l10n` (ARB) |
| Utilities | `crypto`, `pointycastle`, `qr_flutter`, `flutter_markdown_plus` |

Pinned on purpose: `google_mlkit_text_recognition` 0.17.x and `image_cropper` 12.x.
Newer releases require Flutter ≥ 3.47, which is incompatible with the current SDK.

## Project structure

```text
lib/
├── main.dart                 # bootstrap: locale, database, timezone, storage, notifications
├── app/
│   ├── app.dart              # MaterialApp.router, theme, localization wiring
│   ├── providers/            # DI, one file per module (app_providers re-exports)
│   ├── router/               # go_router configuration and route constants
│   ├── theme/                # Material 3 theme and status colors
│   ├── shell/                # global AI floating entry
│   └── presentation/         # main shell, notification coordinator
├── core/
│   ├── constants/            # constants and storage keys
│   ├── database/             # open/migrate; schema/ and migrations/ per version
│   ├── exceptions/           # unified error model
│   ├── localization/         # locale resolver, global string access, context extension
│   ├── registry/             # feature registry and its localization
│   ├── security/             # crypto, outbound guard, clipboard, screen protection
│   ├── services/             # notifications, storage, OCR, timezone, system settings
│   ├── utils/                # date/time, ids, logging, validation, debounce
│   └── widgets/              # shared loading/empty/error/dialog helpers
├── features/                 # tasks, assets, knowledge_base, authenticator,
│                             # ai_assistant, toolbox, workspace, backup, settings
└── l10n/
    ├── app_en.arb            # template (English)
    ├── app_zh.arb            # Simplified Chinese
    └── generated/            # gen_l10n output — do not edit
```

## Getting started

Requirements: Flutter 3.44.x (Dart 3.12.x) plus the Android SDK or Xcode as needed.

```bash
flutter pub get
flutter gen-l10n          # regenerate l10n from ARB (also runs as part of the build)
flutter run
```

Everyday checks:

```bash
dart format .
flutter analyze
flutter test
```

## Android build

```bash
flutter build apk --release --split-per-abi
flutter build appbundle --release
```

- `namespace` and `applicationId` are both `io.github.zgx.toolbox`.
- `minSdk 24`, `compileSdk 37`, Java 17 with core library desugaring (required by
  `flutter_local_notifications`).
- The ML Kit Chinese text-recognition model is bundled by the app itself.
- The release build currently uses the **debug signing config** inherited from the
  Flutter template. Configure your own keystore before publishing.

Verify the identifier on the built artifact instead of trusting Gradle:

```bash
$ANDROID_HOME/build-tools/<version>/aapt2 dump badging \
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk | head -1
```

## iOS build

```bash
flutter build ios --release
```

- Bundle identifier: `io.github.zgx.toolbox`; the test target uses
  `io.github.zgx.toolbox.RunnerTests`.
- The display name is localized through `ios/Runner/{en,zh-Hans}.lproj/InfoPlist.strings`
  (ToolBox / 工具匣), and `CFBundleLocalizations` declares `en` and `zh-Hans`.
- Camera, photo library and Face ID usage descriptions are localized in the same files.
- The Chinese text-recognition Pod (`GoogleMLKit/TextRecognitionChinese`) has not been
  verified in this environment; without it Chinese OCR may fall back to the Latin model.

## AI service configuration

1. Open **Settings → AI service configuration**.
2. Fill in the service name, base URL (with or without `/v1`), API key, model,
   temperature, max tokens and timeout, and choose whether to enable streaming and tool
   calling.
3. Use **Test connection** before saving.

Notes:

- The API key is stored in platform secure storage, never in SQLite or logs.
- All model traffic goes through a single client with an outbound guard that blocks
  credential-looking user input and masks business data before sending.
- Without tool calling, the assistant falls back to injecting a local task summary and
  loses write capability.

## Privacy and security

- Core business data (tasks, assets, knowledge documents, chat history, preferences)
  lives in a local SQLite database inside the app sandbox.
- OCR runs fully on-device; images are not uploaded and are not kept after import.
- TOTP codes are generated offline. MFA secrets live in platform secure storage, are
  excluded from regular backups, and are only accessible after device authentication.
- Network tools (DNS, SSL, HTTP, TCP) contact only the host you enter.
- The AI assistant sends data to **the endpoint you configure**. Only text you approve
  is sent; images are never sent. Sensitive pages are excluded from AI context.
- Backups: a regular business backup (tasks, assets, knowledge, chat, tool preferences)
  and a separate encrypted MFA backup. Both use AES-256-GCM with a PBKDF2-derived key.
  The regular backup deliberately excludes MFA secrets and API keys.
- Android system backup is disabled for this app; use the in-app encrypted backup.
- The app has not undergone third-party security certification.

## Internationalization

- Supported locales: **English (`en`)** and **Simplified Chinese (`zh`)**.
- The language follows the system by default. A manual override is available in
  **Settings → Language** and is persisted in the `app.locale` preference.
- Resolution matches the system locale list by language code in priority order.
  `zh_TW` / `zh_HK` intentionally fall back to Simplified Chinese; unsupported languages
  fall back to English.
- Switching language takes effect immediately: no restart, no database reinitialization,
  no task or notification regeneration.
- Built-in categories and tool names resolve from stable IDs at display time.
  **User-created content (task titles, custom categories, documents, tags, asset names)
  is never translated.**
- Dates and numbers use the current locale; the 12/24-hour clock follows the system
  setting rather than the language.
- Local notifications use the language that was active when they were scheduled.

Details and the workflow for adding a language:
[docs/INTERNATIONALIZATION.md](docs/INTERNATIONALIZATION.md).

## Package migration

The application ID changed from `com.example.zodiac` to `io.github.zgx.toolbox` in
V3.4.0. Android and iOS treat this as a **different app**: it cannot be installed over
the old version and cannot read the old app's private data.

Migration path (manual, by design):

1. In the **old** app: export a regular encrypted backup and a separate MFA backup.
   Keep both passwords.
2. Install the new build.
3. Import the regular backup, then the MFA backup.
4. Re-enter the AI base URL, model and API key.
5. Re-grant notification, exact-alarm, camera, photo and biometric permissions, and let
   the app reschedule reminders.
6. Verify tasks, assets, documents, attachments and MFA codes before uninstalling the
   old app.

Existing backup files remain importable: the header records the app version that created
the file, and decryption derives its authenticated data from that recorded version rather
than from the currently running one.

See [docs/PACKAGE_MIGRATION.md](docs/PACKAGE_MIGRATION.md).

## Known limitations

- **Reminder delivery is not guaranteed.** Forced stop, disabled notifications, vendor
  battery restrictions, missing exact-alarm permission and the iOS pending-notification
  limit can delay or drop reminders. The app reports permission state and offers a
  health-check page.
- **"Scheduled" is not "delivered".** The health page counts notifications handed to the
  OS, not delivered ones.
- **Vendor background restrictions cannot be detected.** The health page shows
  "unknown" instead of guessing.
- **Notification actions open the app.** Fully silent background handling is not
  implemented.
- **AI requires network access** and a working third-party endpoint. Failures are
  reported in the UI and never block task management.
- **AI writes require confirmation** and plans expire after 30 minutes.
- **Batch update of tasks is not implemented**; single-task update supports
  `scope=series`.
- **No web or desktop support.**
- **Release signing is not configured** (debug signing is used).
- **OCR quality depends on the screenshot.** Table reconstruction is heuristic and
  merged cells may need manual correction.
- **AI field mapping can still be wrong.** The preview step must be reviewed by the user.
- **Original images are not stored**, so re-checking an import requires a new capture.
- **Some UI text is not translated yet.** V3.4.0 covers the app shell, tasks, workspace,
  knowledge base home, settings, the feature registry, built-in categories, notifications
  and error mapping. Remaining deep pages (asset OCR flow, MFA detail, AI chat internals,
  knowledge editor) still render Chinese source strings; the follow-up work is tracked in
  [docs/INTERNATIONALIZATION.md](docs/INTERNATIONALIZATION.md).

## Development conventions

- Read [AGENTS.md](AGENTS.md) first — it is the single global rule set.
- Do not change the database file name, notification channel IDs, secure-storage prefixes
  or backup format versions when renaming the app.
- User-visible strings must come from `AppLocalizations` (`context.l10n` in widgets,
  `AppL10n.strings` in services). Do not hardcode UI text.
- Regenerate l10n after editing ARB files; never edit `lib/l10n/generated/*` by hand.
- `dart format .` → `flutter analyze` → `flutter test` must all pass before merging.

## Contributing

1. Open an issue describing the bug or proposal.
2. Create a focused branch and follow the existing layering rules.
3. Add or update tests; do not delete or weaken existing assertions.
4. Update `CHANGELOG.md` and any affected module document.
5. Run the full gate: `dart format .`, `flutter analyze`, `flutter test`.

## License

Released under the [MIT License](LICENSE).

Copyright (c) 2026 gx-ydd

You may use, copy, modify, merge, publish, distribute, sublicense and sell copies of
this software, provided that the copyright notice and this permission notice are
included in all copies or substantial portions of the software. The software is
provided "as is", without warranty of any kind.

Note that the MIT License covers this repository's own source code only. Third-party
dependencies (listed in `pubspec.yaml`) remain under their respective licenses, and
the app name, icon and other brand assets are not granted for use in a way that
suggests endorsement.
