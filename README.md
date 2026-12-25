# hacker_pen

A Hacker News reader for iPhone, iPad, Mac, Android, Linux and Windows.

iPhone, iPad and Mac have a native SwiftUI app in [apple/](apple). The other
platforms use the Flutter app in this folder.

## Apple app

The app needs iOS, iPadOS or macOS 26. Open `apple/HackerPen.xcodeproj` in Xcode
27.2 or later and run the HackerPen scheme. One target covers all three systems,
and there are no third-party packages. The bundle ID is still
`dev.suica.hackerPen`, but the app does not import keys or settings from the
Flutter version.

A simulator needs no signing. To run the app on a Mac or a device, choose your
own team and a bundle ID of your own under Signing & Capabilities, and do not
commit that change. The Mac app needs this too, because its Keychain access group
requires a provisioning profile.

### Layout

News is the story list. The panel has the comments and the summary of the open
article.

| Window | Layout |
| --- | --- |
| iPhone, closed iPhone Duo, narrow iPad window | One screen at a time, with a tab for each feed and the panel in a resizable sheet |
| iPad, open iPhone Duo, large iPhone on its side | News and article, or article and panel |
| Half-open iPhone Duo with iOS 27.1 | Article on one side of the fold, panel on the other |
| Mac below 720 points | One thing at a time |
| Mac from 720 points | News and article, or article and panel |
| iPad or Mac from 1100 points | News, article and panel |

Where only two columns fit, opening the panel hides News until the panel closes.
Choosing another story keeps the panel open, but a new summary waits until you
ask for it. Resizing, turning and folding keep the article, its web page and all
scroll positions.

Every window has its own feed, article and panel. A launch always starts with
Top Stories. The app is dark only. Its colors already have light values for a
later version.

| Shortcut | Action |
| --- | --- |
| Command + R | Refresh the stories |
| Command + , | Open the settings |
| Command + B | Show or hide News |
| Command + Shift + B | Show or hide the panel |
| Command + [ | Close the profile, then the panel, then the article |
| Escape | Close the panel, then the article |

### Source layout

- `apple/HackerPenKit/`: a Swift package with everything that is not a view, such
  as Hacker News and AI requests, settings, text parsing and the state of a
  window.
- `apple/HackerPen/`: the views, with one folder for each part of the screen.
  `Window/` has the layouts, and `Design/` has the spacing, fonts and shared
  parts. The colors are in `Assets.xcassets/Palette/`.
- `apple/HackerPenUITests/`: the main flows on a phone and on a wide screen.

### Checks

```sh
cd apple
swift test --package-path HackerPenKit
xcodebuild test -project HackerPen.xcodeproj -scheme HackerPen \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:HackerPenUITests
```

In Xcode, Command + U on a simulator runs both. Run the UI tests on an iPad
simulator as well, because the tests of the wide layout and the keyboard run only
there. They start the app with `-fixtures`, which replaces the Keychain and the
answers of Hacker News and OpenAI with made-up data. Articles still load from the
web. The same argument is handy when you try something without an API key.

CI runs the package tests, a Mac build, and the UI tests on an iPhone and an iPad.

### App Store

Submission texts are drafted in
[docs/app-store-metadata.md](docs/app-store-metadata.md). What is still missing
is listed in [docs/app-store-readiness.md](docs/app-store-readiness.md). The app
is not ready to submit yet.

## Flutter app

The Flutter app runs on Android, Linux and Windows. It shows one screen at a time
on all of them. With a keyboard, Escape or Control + [ goes back.

### Source layout

- `lib/src/core/`: shared API clients, AI configuration, platform bridges,
  reading preferences, design-system components, and utilities.
- `lib/src/features/*/data/` and `domain/`: feature repositories and models.
- `lib/src/features/*/presentation/views/`: screens and layout orchestration.
- `lib/src/features/*/presentation/widgets/`: focused UI components, including
  article headers, WebView, summary, feed tabs, and settings controls.
- `lib/src/features/*/presentation/cubit/`: feature state and async operations.
- `test/`: matching core/feature tests and shared fakes in `test/support/`.

### Checks

Use the Flutter SDK pinned in `.fvmrc`:

```sh
fvm install
fvm flutter pub get
fvm dart format lib test tool
fvm flutter analyze
fvm flutter test
```

VS Code formats Dart files on save when the Dart extension is installed.
CI checks formatting, static analysis, and tests. To check formatting without
modifying files, run:

```sh
fvm dart format --output=none --set-exit-if-changed lib test tool
```

## AI setup

1. Open **Settings → Providers & keys** and add a key for OpenAI, Anthropic or
   Gemini. The Mac app has both steps on the **AI** tab of its settings.
2. Open **Active model** and choose a model. Adding or replacing a key does not
   switch the active model.

The app stores one key per provider in the Keychain or the secure storage of the
system, and sends it only to that provider. Anthropic uses the native Messages
API and Gemini the native generateContent API.

Both apps offer a short list of fast, inexpensive models, and only those that the
provider returns for your key. The Apple list is in
`apple/HackerPenKit/Sources/HackerPenKit/AI/ModelCatalog.swift`.
