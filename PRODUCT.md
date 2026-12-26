# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

People who read Hacker News on an iPhone, iPad, Mac or iPhone Duo. They scan a list, open what looks worth their time,
and read the article, the discussion, or both. Those who would rather read a discussion in their own language can have it
translated.

## Product Purpose

Hacker Pen shows the five lists of Hacker News, opens the articles inside the app and puts the discussion next to the
article. It succeeds when reading on each device is better than reading the website there.

## Positioning

The discussion can be translated where it stands, and an article can be summarized, both with the reader's own OpenAI,
Anthropic or Gemini key. There is no Hacker Pen account and no server in between.

## Operating Context

- Phone: short sessions, one hand, one screen at a time.
- iPad, open iPhone Duo and Mac: the article with the other stories or the discussion beside it, with a keyboard on the Mac.
- Articles are other people's web pages. Most of them are light, and they load at their own speed.
- Hacker News has no pictures. A story is a title, a site, points, a number of comments, an author and an age. About half of
  the linked pages offer a picture and most offer a description. The first comment is often worth quoting.

## Capabilities and Constraints

- Lists: Top, New, Best, Ask HN and Show HN, with more stories on scrolling. Discussions with threads, links and code.
  User profiles. Summary of an article. Translation of a discussion or of one comment.
- Native apps: SwiftUI for iOS, iPadOS and macOS 26 or later, no third-party packages. A native Android app comes later.
- Standard system parts come before custom ones.
- Every function stays when the layout changes.
- Not in this version: bookmarks, search, widgets, login, threads that collapse, reading offline.

## Brand Commitments

- The name is Hacker Pen. The icon is a penguin that reads a newspaper.
- The color theme stays: green on near-black when dark, orange on warm paper when light. This version is dark only, but
  every color already has a light value.

## Evidence on Hand

- Live data from the public Hacker News API. There are no users, reviews, numbers or awards to quote.

## Product Principles

- Reading comes first. A control that nobody needs while reading does not stay on the screen.
- The front page is lively enough to browse. It shows what a story is about, not only its title.
- The comments and the summary leave the article alone. It keeps its layout and its place, and it can still be read.
- Use what the system offers, so that the app feels at home on each device.
- Show what is there at once, and fill in the rest as it arrives.
- Never send anything to an AI provider that the reader did not ask for.

## Accessibility & Inclusion

Text follows the reading size of the system, everything works with VoiceOver and a keyboard, and targets on a touch
screen are at least 44 points.
