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

Every feed has a front page with up to three stories side by side. Many show the
picture and the description of the linked page, and others quote a comment. The
feeds are in a tab bar on iPhone, in a tab bar or a sidebar on iPad, and in a
sidebar on the Mac.

A story opens its article. The panel has the comments and the summary of that
article. It never changes the width of the web page, so the lines stay where they
are.

| Window, without its sidebar | Panel |
| --- | --- |
| iPhone (a large one only upright), closed iPhone Duo, narrow iPad window | In a sheet over the lower half. The article above it still scrolls. |
| Less than 960 points wide | Below the article |
| From 960 points, or from 760 if it is lower than 500 | In the column beside the article, in place of the other stories |
| Half-open iPhone Duo with iOS 27.1 | In the same column, on the other side of the fold |

You can hide the column to give the article the whole width. The panel then opens
below the article, or in a sheet on an iPhone. Choosing another story keeps the
panel open, but a new summary waits until you ask for it. A post without a page
has no summary and shows its comments. Resizing, turning and folding keep the
article, its web page and all scroll positions. A web page arranges its text again
for another width, so there the text can move by a few paragraphs.

Every window has its own feed, article and panel. A launch starts with Top
Stories. It shows the stories of the last launch while it loads new ones, unless
they are more than an hour old. The app is dark only. Its colors already have
light values for a later version.

To get pictures and descriptions, the app asks the linked websites, without
cookies and never in Low Data Mode. You can turn this off under
**Settings → Reading → Show link previews**.

| Shortcut | Action |
| --- | --- |
| Command + R | Refresh the stories |
| Command + Shift + R | Reload the comments |
| Command + , | Open the settings |
| Command + Option + Down or Up | Open the next or the previous story |
| Command + B | Show or hide the stories beside the article |
| Command + Shift + B | Show or hide the comments |
| Control + Command + S | Show or hide the sidebar, on iPad and Mac |
| Command + [ | Close the profile, then the panel, then the article |
| Escape | Close the panel, then the article |

### Source layout

- `apple/HackerPenKit/`: a Swift package with everything that is not a view, such
  as Hacker News and AI requests, link previews, settings, text parsing and the
  state of a window.
- `apple/HackerPen/`: the views, with one folder for each part of the screen.
  `Stories/` has the front page, `Window/` has the layouts of an article, and
  `Design/` has the spacing, fonts and shared parts. The colors are in
  `Assets.xcassets/Palette/`.
- `apple/HackerPenUITests/`: the main flows on a phone and on a wide screen.

[PRODUCT.md](PRODUCT.md) says what the app is for, and [DESIGN.md](DESIGN.md) how
it looks and why.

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
