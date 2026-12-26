# Hacker Pen Agent Guide

## Project

Hacker Pen is an app for reading Hacker News. There are two code bases:

- `apple/`: the native SwiftUI app for iPhone, iPad and Mac.
- Everything else: the Flutter app for Android, Linux and Windows.

The project intentionally does not support Flutter Web; do not recreate or commit a `web/` directory.

## Apple App

Stack: SwiftUI, Swift 6, Observation, WebKit's `WebView` and `WebPage`, the Keychain, `UserDefaults` and Swift Testing. Do not add third-party packages.

Read `PRODUCT.md` and `DESIGN.md` before you change how the app looks or behaves, and update `DESIGN.md` with it.

- One multiplatform target runs on iOS, iPadOS and macOS 26 or later. Put newer API behind `if #available` and keep a version for 26.
- Requests, parsing, settings and the state of a window belong in the `HackerPenKit` package. Views in `HackerPen/` only show them.
- The layout follows the size of the window and never the device. `FrontPageLayout` decides how many stories fit side by side, and `Reader.fitsColumn(in:)` whether there is a column beside an article.
- Opening, closing or switching the comments and the summary never changes the width or the scroll position of the article.
- `ArticleView` is the same view in every layout and gets a new size in one step. A new view, for example after an iPhone turns, can make a web page lose its place.
- What arrives late, such as a picture or a teaser, has its space from the start, so that nothing moves.
- `FrontPageSection` decides which story gets a large place. Those with a picture are for photographs. A story without one is a block with its title and a quote.
- A quote has to make sense alone. `Quote` takes only complete sentences, and none that begins with a word such as "it" or "but" in the middle of a comment.
- Requests for link previews send no cookies, run no scripts, and stop when the reader turns them off.
- Take colors from `Assets.xcassets/Palette` and distances from `Spacing`. The app is dark only, but every color needs a light value too.
- Use the fonts in `Theme.swift`, by what a text is and not by its size. On iOS they follow the size the reader has chosen. Things to press are at least 44 points there.
- Texts for the reader go through `Localizable.xcstrings`. Counts need a singular form.
- Tests never use a real API key and never ask Hacker News or an AI provider. The package tests use `FakeServer` and `LocalServer`. The UI tests start the app with `-fixtures`, but articles still load from the web. They use XCTest, because Swift Testing works in UI tests only since Xcode 27.3 and the CI has 27.2.

Run these before handing off changes:

```sh
cd apple
swift test --package-path HackerPenKit
xcodebuild build -project HackerPen.xcodeproj -scheme HackerPen -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild test -project HackerPen.xcodeproj -scheme HackerPen -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:HackerPenUITests
```

When you change a layout or a keyboard shortcut, run the UI tests on an iPad simulator too. CI does the same in `.github/workflows/apple.yml`.

The rest of this guide is about the Flutter app, except for Git Hygiene.

## Tech Stack

- Flutter app written in Dart.
- Flutter SDK is pinned with FVM to `3.41.9`; use the `.fvmrc` value as the source of truth when it changes.
- State management uses `flutter_bloc`.
- Hacker News data access uses `http`, repository classes, and `cached_query` for in-memory server-state caching.
- Detail pages can use `webview_flutter` where embedded web content is required.
- AI settings and secrets use `shared_preferences` and `flutter_secure_storage`.
- Supported platform targets are Android, Linux, and Windows. Apple platforms have the native app, and Flutter Web is intentionally unsupported.

## Toolchain

Use FVM for every Flutter and Dart command.

Pinned SDK:

```sh
fvm install
fvm flutter --version
```

Common commands:

```sh
fvm flutter pub get
fvm dart format lib test tool
fvm flutter analyze
fvm flutter test
```

Run targets:

```sh
fvm flutter run -d android
fvm flutter run -d linux
fvm flutter run -d windows
```

Do not use plain `flutter` or `dart` unless diagnosing a local machine issue. The repo is pinned with `.fvmrc` so CI and local development should use the same Flutter version.

## Architecture

Keep source code under `lib/src`.

Current structure:

```text
lib/
  main.dart
  src/
    app.dart
    core/
      ai/
      api/
      design_system/
      domain/
      navigation/
      platform/
      settings/
      theme/
      utils/
    features/
      item_detail/
      items/
      reading/
      settings/
```

Guidelines:

- `core/` contains shared app infrastructure, shared Hacker News domain objects, theme, and utilities.
- `features/*` contains feature-specific data, domain, and presentation code.
- Shared domain types such as `HnItem` and `StoryType` belong in `core/domain`, not inside one feature.
- Feature UI should not call HTTP APIs directly. Use repositories and cubits.
- Server-state fetching and caching belongs in `ApiClient`, using `cached_query`. Feature API services should map domain endpoints and decode responses.
- Keep platform folders close to Flutter defaults unless a platform-specific permission, entitlement, signing, or app identity change is required.

## Flutter Style

Prefer current stable Flutter and Dart idioms:

- Use `const` constructors where possible.
- Prefer pattern matching and switch expressions when they make state handling clearer.
- Keep widgets small and private when they are only used by one view.
- Keep async state transitions explicit in cubits.
- Avoid broad refactors when a focused change solves the problem.
- Do not keep reusable parsing/formatting helpers as private widget functions (for example `_host`); move them to shared util functions or extensions under `lib/src/core/utils`.
- Do not use `SizedBox` only for visual gaps between children in `Row`/`Column`; prefer the built-in `spacing` property on `Row`/`Column`.
- Prefer `Theme.of(context).textTheme` styles and `copyWith` for text styling; avoid creating ad-hoc full `TextStyle(...)` objects unless there is no suitable theme base style.

## Infra

CI is defined in `.github/workflows/flutter.yml` and should run:

```sh
fvm flutter pub get
fvm dart format --output=none --set-exit-if-changed lib test tool
fvm flutter analyze
fvm flutter test
```

The minimum expected local verification before handing off changes is:

```sh
fvm dart format lib test tool
fvm flutter analyze
fvm flutter test
```

Network requests are cached in memory with `cached_query`. Keep cache keys stable, serializable, and semantic in the TanStack Query style. Prefer keys from `HnQueryKeys`, such as `['hn', 'item', id]` and `['hn', 'storyIds', type.name]`; endpoint paths are fetcher details, not cache-key design.

## Platform Notes

- Android requires `android.permission.INTERNET` in the main manifest because the app calls the Hacker News API.
- Web is intentionally removed.

## Git Hygiene

Commit source, configuration, platform templates, lockfiles, and tests.

Commit messages:

- Use Conventional Commits: `<type>(optional-scope): <description>`.
- Use common types such as `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `build`, and `chore`.
- Keep the description concise, imperative, and lowercase unless it contains a proper noun.
- Add a readable scope when it helps, for example `style(items): compact story rank column`.
- Avoid vague generated-agent wording such as `codex changes`, `update files`, or `misc fixes`.
- Mention tests, docs, or platform updates in the body when they are part of the change.

Pull request titles:

- Use the same Conventional Commits shape as commit subjects: `<type>(optional-scope): <description>`.
- Do not prefix PR titles with `codex`.
- Prefer readable titles such as `style(items): compact feed layout` or `docs(agent): document Flutter workflow`.

Do not commit:

- `.dart_tool/`
- `.fvm/`
- `build/`
- IDE workspace state such as `.idea/` and `xcuserdata/`
- local Android files such as `local.properties`
