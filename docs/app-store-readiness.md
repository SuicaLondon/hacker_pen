# Apple platform release readiness

Updated: December 26, 2026.

The app for iPhone, iPad and Mac is the native SwiftUI app in `apple/`. It is not
ready for the App Store until the open requirements below are resolved.

## What has been checked

The checks in `README.md` pass on this revision. The app was also used by hand and
by script on iOS 27.3 simulators of iPhone 18 Pro, iPad Air 11-inch and 13-inch,
iPad mini and iPhone Duo, and on a Mac with macOS 27.3.

These things have not been checked:

- iOS, iPadOS and macOS 26. The project sets them as the minimum, but only
  version 27 was available. Parts that need 27 have a fallback that has never run.
- Signed builds and physical devices. The Mac build was signed ad hoc and
  without the Keychain access group, so saving a key on a Mac is untested.
- Requests to real AI providers. The tests use made-up answers.

## Prepared in the repository

- The bundle ID `dev.suica.hackerPen` and the developer team are the same as
  before. One target builds the iOS and the macOS app. Registration, distribution
  certificates and provisioning still have to be checked in the developer account
  before an archive can be signed.
- The version starts at 0.1.0 (1). Raise it above the last uploaded build if
  App Store Connect already has one.
- The app is in the News category and uses the existing icon at every size.
- The Mac app runs in the App Sandbox with outgoing network access only.
- `NSAllowsArbitraryLoadsInWebContent` lets article pages load over HTTP, because
  the app has no influence on the sites that stories link to. The app tries HTTPS
  first. For the summary of a site without HTTPS, it loads the page once more in a
  web view that is not on the screen. Link previews and requests to Hacker News
  and the AI providers always use HTTPS. Explain this in the review notes.
- API keys are in the Keychain. The Mac app has the Keychain access group for
  that in `apple/Config/HackerPen-macOS.entitlements`.
- `app-store-metadata.md` has drafts of the store texts and review notes. No App
  Store Connect record or public website has been created or updated.

## Behavior to validate on devices

`README.md` describes the layouts and the shortcuts. Check at least these:

- The front page of every feed while its pictures arrive. Nothing moves, and the
  place in the list is the same after an article.
- iPhone upright: the header of an article hides while you scroll down, a swipe
  from the edge leads back, and the sheet with the comments opens at both heights.
- iPhone on its side: the same, but the sheet has only its full height. A large
  iPhone has a column there instead of a sheet, and its header stays.
- iPad in both orientations, in Split View, and in a window that you resize
  without a break. The article, its web page and all scroll positions stay, but
  the text of a web page can move by a few paragraphs when the width changes.
  Upright, the comments are below the article on most iPads.
- A long web page after you leave its article and open it again. It is at the same
  line.
- iPhone Duo closed, half open and open, with an article and its comments. The
  simulator does all of this, but do not advertise iPhone Duo before a test on
  the device.
- Mac from the smallest to the largest window, in full screen, with the
  keyboard, a mouse and a trackpad. Drag an edge of the window slowly and fast,
  with and without an article and its panel.
- Several windows on iPad and Mac. Each has its own feed, article and panel.
- VoiceOver and the largest text sizes.
- A change of the model, a key or the language in the settings discards the
  current summary and translations. It starts no AI request by itself.

The privacy policy comes with the app from `assets/privacy_policy.txt` and is
under Settings > Privacy > Privacy Policy. On the Mac it is on the Privacy tab.
Publish the same text at a public HTTPS address for App Store Connect.

## Public privacy and support information: pending

- Confirm the developer's public support contact and replace the policy's App Store support-contact reference with a direct contact method.
- Publish the policy and verify its public URL without signing in. No public policy URL has been deployed by this change.
- Configure the Support URL and Privacy Policy URL in App Store Connect.
- Review the App Privacy answers against actual third-party processing and retention. On-device storage alone is not collection, but the developer's lack of a backend does not establish the practices of AI providers or embedded websites.
- The policy describes existing behavior. The user has deferred the explicit AI
  consent flow. It remains an open submission requirement: disclose the selected
  provider and data being sent, obtain explicit permission before sharing
  personal data with third-party AI, and provide a way to withdraw permission.
  Saving an API key or displaying the policy is not a claim that this flow exists.

## Hacker News content controls: deferred

Hacker Pen is a read-only client for public Hacker News data. It does not offer posting, messaging, or an app account. The story lists, the comments and the quotes on the front page leave out items marked `deleted` or `dead` by Hacker News. A story or a quote that is removed later stays until the list is loaded again.

Do not claim that the app already provides reporting or author blocking. Those features are absent. Apple Guideline 1.2 does not state a blanket exception for third-party read-only clients.

The user has deferred reporting and local author blocking from this adaptation.
Before submission, provide a working public contact, decide how users report
objectionable content with a timely response process, and address author blocking.
These features do not inherently require a custom social-network backend.
Reliance on upstream moderation alone remains an unresolved review risk, not a
guarantee of compliance.

## Signed builds and device validation: pending

- Test signed builds on a physical iPhone, a physical iPad, and Mac. Cover
  offline use, failed article pages, missing or invalid AI keys, exhausted
  provider quotas, and returning while requests are pending.
- On each signed platform, save a temporary provider key, read it after relaunch,
  replace it, remove it, and verify removal after relaunch. Use a dedicated test
  credential; never include an API key in source, screenshots, logs, or this doc.
  Validate entitlement expansion and provisioning against the signed archive.
- Check the archive's privacy report against the behavior of the app.
  `apple/HackerPen/PrivacyInfo.xcprivacy` declares `UserDefaults`, the only API
  in the app that needs a reason, and no tracking. It does not list any collected
  data yet, because the App Privacy answers are still open.
- Give App Review working access to advertised AI functionality. Supply a
  funded, revocable review credential securely in App Store Connect for at least
  one tested provider, with setup instructions and billing disclosure. Do not
  ask reviewers to obtain or fund their own key. This credential is still pending.
- Capture screenshots from the final running app on the relevant iPhone, iPad,
  and Mac sizes. Complete the age-rating questionnaire for public Hacker News
  content and embedded browsing; do not assume a low rating from the app's icon.
- Confirm copyright owner, distribution territories, pricing, App Privacy
  answers, and export-compliance answers before replacing draft metadata. Keep
  the current bundle ID and avoid enabling encryption exemptions without review.
- Produce and validate signed distribution archives after the missing account,
  metadata, and consent/content-control requirements have been resolved. Local
  tests, simulator builds, and unsigned builds do not complete this step.

## Apple references

- https://developer.apple.com/app-store/review/guidelines/#user-generated-content
- https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage
- https://developer.apple.com/app-store/review/guidelines/#data-use-and-sharing
- https://developer.apple.com/app-store/app-privacy-details/
- https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- https://developer.apple.com/help/glossary/universal-purchase/
- https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox
- https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowsarbitraryloadsinwebcontent
