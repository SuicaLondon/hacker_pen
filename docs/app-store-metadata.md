# App Store metadata drafts

Updated: December 26, 2026.

These English drafts cover the reading and optional AI features of the native app
for iPhone, iPad and Mac. They have not been uploaded. Do not submit until
the requirements in `app-store-readiness.md` are resolved and the text matches
the final signed build.

## Product fields

| Field | Draft |
| --- | --- |
| App name | Hacker Pen |
| Subtitle | Hacker News for every screen |
| Primary category | News |
| Keywords | news,technology,programming,startups,reader,comments,summary,translation |
| Copyright | 2026 Suica; confirm the legal rights holder before submission |
| Support URL | Pending a public HTTPS page with a direct support contact |
| Privacy Policy URL | Pending publication of `assets/privacy_policy.txt` |
| Pricing and availability | Pending owner confirmation |
| Age rating | Pending questionnaire based on public content and embedded browsing |

Use the existing `dev.suica.hackerPen` bundle ID. iPad belongs to the iOS platform;
the native Mac build can be added as macOS under the same app record. The
developer-account registrations and existing App Store Connect record must be
checked before making any account changes.

## Description

Read Hacker News with Hacker Pen, an independent reader for iPhone, iPad, and Mac.

Every list is a front page, with pictures and descriptions from the linked pages
and quotes from the comments. Browse Top, New, Best, Ask and Show, follow comment
threads, and look at user profiles.

Linked articles open inside the app. The comments never get in the way of the
article. On iPhone, they come up in a sheet, and the article above it still
scrolls. On iPad and Mac, they open beside or below the article, which keeps its
width. Open several windows to read more than one article at a time.

Optional AI tools summarize linked articles and translate comments into your
selected language. Connect your own OpenAI, Anthropic, or Google Gemini API key,
then choose an available model. Requests go directly to your chosen provider and
may incur charges under your provider account. Reading Hacker News does not
require an AI key or a Hacker Pen account.

Hacker Pen stores preferences on your device and saves API keys in the operating
system's secure storage. It does not operate an analytics service or a backend
for your reading activity or AI requests. Hacker News, article websites, and AI
providers process network requests under their own policies.

Hacker Pen is an independent application and is not affiliated with Y Combinator
or Hacker News.

## Promotional text

Follow Hacker News stories and discussions on iPhone, iPad, and Mac. Optional AI
summaries and translations use your chosen provider.

## What's New

- Hacker Pen is now a native app with the Liquid Glass design of iOS 26 and
  macOS 26.
- Every list is a front page with pictures, descriptions and quotes.
- Lists load more stories as you scroll.
- Comments appear as they arrive, with their links, italics and code.
- iPad and Mac open several windows, each with its own article.
- Newer AI models are available for summaries and translations.
- The app needs iOS 26, iPadOS 26 or macOS 26. API keys and settings from earlier
  versions have to be entered again.

Use these notes only for an update. Omit the What's New field for an initial
release if App Store Connect does not request it.

## Review notes draft

The text below needs final device/build details, public URLs, and working AI
review credentials before use. It must not be used to claim that deferred AI
consent or content-control requirements have been completed.

```text
Hacker Pen is an independent, read-only client for public Hacker News content.
There is no Hacker Pen account, login, posting, messaging, or in-app purchase.
Reading stories, comments, and public user profiles does not require AI setup.

The app is written in SwiftUI for iPhone, iPad and Mac. The Mac app runs in the
App Sandbox. iPad and Mac support several independent windows.

Selecting a story opens its article. On iPhone, except a large one on its side,
and in narrow iPad windows, the buttons at the bottom of the article open the
comments and the summary in a sheet. Elsewhere, they are at the top right. In wide
windows, the comments and the summary open in the column beside the article, in
place of the other stories. In smaller windows they open below the article.

With a keyboard, Command + B hides or shows the stories beside an article, and
Command + Shift + B hides or shows the comments. Command + R refreshes the
stories, Command + [ goes back, and Command + comma opens the settings.

The front page requests the pages that the stories link to, and shows the picture
and the description that each page has chosen for itself. Settings > Reading >
Show link previews turns these requests off. The front page also quotes a few
sentences from public Hacker News comments, with the names of their authors.

Articles open in a WebKit view. NSAllowsArbitraryLoadsInWebContent is enabled
because Hacker News links to independent third-party websites whose transport
policies we do not control. The app tries HTTPS first. The exception covers only
this web content. That includes a summary of a site without HTTPS, for which the
app loads the page in a web view that is not on the screen. Requests to the Hacker
News API and the AI providers always use HTTPS.

AI summaries and translations are optional. To test them, open Settings >
Providers & keys, choose the supplied review provider, and save the dedicated
review key supplied in App Review Information. Then open Active model and select
a model. On the Mac, both are on the AI tab of the settings. Open a story and use
Summary, or open the comments and use Translate. Do not use a personal or
production key. Provider requests are billed to the supplied provider account.
The review key must remain active and funded throughout review and may be revoked
afterward.

The app sends the selected article URL and extracted article text for summaries,
or the text of comments for translations, directly to the chosen provider.
Keys are stored in the operating system's secure storage and can be removed in
Settings > Providers & keys. The privacy policy is available in Settings >
Privacy > Privacy Policy.

Before submission, replace this paragraph with the final signed-build validation
details, public support/privacy URLs, and the completed AI-consent and
content-reporting/blocking behavior. Those requirements are currently deferred;
this draft is not a submission-ready review note.
```

Provide the funded review key through App Store Connect's private review fields,
not this file, screenshots, source code, or public store metadata. If no funded
review setup is available, resolve it before submitting advertised AI features.

## Screenshot capture plan

Capture the final app in use, with API keys and private provider details hidden:

1. iPhone front page, an article, and its comments in the sheet.
2. iPad upright and on its side, with the front page and an article with its
   comments. Upright, they are below the article on most iPads.
3. Mac with the front page, an article and its comments, a narrower window, and
   the settings window.
4. Optional summary or translation using a funded test account and public content.

Select the screenshot sizes required by the actual App Store Connect records at
submission time. Keep metadata accurate for the shipped layout. Do not claim
support for iPhone Duo before a test on the device, and show no made-up devices.

## Apple references

- https://developer.apple.com/app-store/review/guidelines/
- https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/
- https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/
