---
name: Hacker Pen
description: A front page for Hacker News, and a quiet place to read the articles and their comments.
colors:
  paper: "#0A0A0A"
  paper-light: "#F6F0DF"
  surface: "#101312"
  surface-light: "#FFFBF0"
  surfaceMuted: "#171A18"
  surfaceMuted-light: "#F9EBD4"
  highlight: "#0C2115"
  highlight-light: "#FFF0D9"
  ink: "#F2F4F0"
  ink-light: "#1D1D1B"
  inkMuted: "#A8A79F"
  inkMuted-light: "#625E55"
  inkSubtle: "#686D68"
  inkSubtle-light: "#8A8375"
  rule: "#393832"
  rule-light: "#D8CBB6"
  brand: "#00BC52"
  brand-light: "#FF6600"
  danger: "#FF6B6B"
  danger-light: "#B3261E"
typography:
  leadTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "40px"
    fontWeight: 700
  leadTitleNarrow:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "32px"
    fontWeight: 700
  articleTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "32px"
    fontWeight: 700
  pageTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "30px"
    fontWeight: 700
  pageTitleNarrow:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "26px"
    fontWeight: 700
  featureTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "24px"
    fontWeight: 700
  cardTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "20px"
    fontWeight: 600
  rowTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "17px"
    fontWeight: 600
  columnTitle:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "15px"
    fontWeight: 600
  largeQuote:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "23px"
    fontWeight: 400
  cardQuote:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "19px"
    fontWeight: 400
  quote:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "16px"
    fontWeight: 400
  smallQuote:
    fontFamily: "New York, ui-serif, serif"
    fontSize: "15px"
    fontWeight: 400
  reading:
    fontFamily: "system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 400
  teaser:
    fontFamily: "system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 400
  name:
    fontFamily: "system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 600
  detail:
    fontFamily: "system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
  code:
    fontFamily: "ui-monospace, monospace"
    fontSize: "13px"
    fontWeight: 400
rounded:
  mark: "4px"
  small: "12px"
  block: "16px"
  lead: "22px"
spacing:
  xSmall: "4px"
  small: "8px"
  medium: "12px"
  large: "16px"
  margin: "20px"
  xLarge: "24px"
  xxLarge: "40px"
components:
  lead-block:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.ink}"
    typography: "{typography.leadTitle}"
    rounded: "{rounded.lead}"
    padding: "32px"
  feature-block:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.ink}"
    typography: "{typography.featureTitle}"
    rounded: "{rounded.block}"
    padding: "{spacing.xLarge}"
  card-block:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.ink}"
    typography: "{typography.featureTitle}"
    rounded: "{rounded.block}"
    padding: "{spacing.margin}"
  large-picture:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.block}"
  row-picture:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.small}"
    width: "132px"
    height: "88px"
  row-picture-narrow:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.small}"
    size: "84px"
  column-story:
    textColor: "{colors.ink}"
    typography: "{typography.columnTitle}"
    rounded: "{rounded.small}"
    padding: "{spacing.medium}"
  column-story-hover:
    backgroundColor: "{colors.surfaceMuted}"
  column-story-selected:
    backgroundColor: "{colors.highlight}"
  column-picture:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.small}"
    size: "52px"
  thread-block:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    typography: "{typography.reading}"
    rounded: "{rounded.block}"
    padding: "0 12px 16px"
  author-mark:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.brand}"
    rounded: "{rounded.mark}"
    padding: "1px 5px"
  code-block:
    backgroundColor: "{colors.surfaceMuted}"
    typography: "{typography.code}"
    rounded: "{rounded.mark}"
    padding: "{spacing.small}"
  button-filled:
    backgroundColor: "{colors.brand}"
    textColor: "{colors.surface}"
  refresh-failure-bar:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.small}"
    padding: "{spacing.medium}"
---

# Design System: Hacker Pen

## Overview

**Creative North Star: "The Front Page"**

Hacker Pen shows Hacker News like the front page of a newspaper. One lead story has a block of its own. The others follow in changing sizes, with their pictures, their first lines and what people say about them. Titles and quotes are in a serif. Facts are in the sans of the system.

A story has no frame. Its picture or its colored block gives it a shape. An article opens inside the app, and its comments never change its layout.

This file describes the native app in `apple/HackerPen`, one target for iPhone, iPad, Mac and iPhone Duo. The values at the top of this file are those of the dark look and of the Mac, in points. The app is dark only for now. Every color already has a light value, listed with the ending `-light`. If this file and the code differ, the code is right: `Design/Theme.swift` for type and spacing, `Assets.xcassets/Palette` for colors.

**Key Characteristics:**

- One lead story, then a rhythm of large and small places.
- Serif for titles and quotes, sans for everything else.
- Near-black paper, deep green blocks, one bright green.
- Flat. The app draws no shadows.
- Standard parts of the system for navigation, toolbars, sheets, forms and menus.
- Reading does not move.

## Colors

Green on near-black when dark, orange on warm paper when light. Each color is one asset with two values, so a view never asks which look is active to choose a color.

### Primary

- **Brand** (`brand`): names of people who are quoted, the points of a story with 300 or more, links, list markers in a summary, initials and symbols in picture tiles, the "OP" mark, and the filled button. It is also the accent color of the app. On the Mac the app sets it itself, so it does not follow the accent color of the system.
- **Highlight** (`highlight`): the block of a story, the open story in the column, the background of icons and initials, and the background of the "OP" mark.

### Neutral

- **Paper** (`paper`): the background of the window, the front page, the article, the column and the bars above an article.
- **Surface** (`surface`): thread blocks, the empty place of a picture, the refresh failure bar, and the tint of the buttons in front of a web page. It is also the text color on the filled button.
- **Muted surface** (`surfaceMuted`): a story below the pointer or while it is pressed, code blocks, and the rows of a form on iPhone and iPad.
- **Ink** (`ink`): titles, quotes, comments and other text to read.
- **Muted ink** (`inkMuted`): teasers, facts, ages and explanations.
- **Subtle ink** (`inkSubtle`): only the tint of a panel button that is on. The system writes white on it. It is not a text color: on paper it has a contrast of 3.75 to 1.
- **Rule** (`rule`): only the lines beside nested replies. The edges of the column and the panel use the divider of the system.

### Feedback

- **Danger** (`danger`): the title of a failure in a summary or a refresh, the message below comments that could not be loaded, and a failure in the settings. Failures that fill a whole screen use `ink` and `inkMuted`.

### The light look

The colors are ready, the look is not. Before it ships:

- Remove `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` from both build configurations, and the dark appearance that `HackerPenApp.swift` sets on the Mac.
- Decide how small text in `brand` stays readable. The light value has a contrast of 2.58 to 1 on `paper` and 2.62 to 1 on `highlight`. The dark value has 7.84 and 6.68.
- Check the filled button. `surface` on `brand` has 2.84 to 1 when light and 7.40 to 1 when dark.
- Check the panel buttons and the buttons in front of a web page. The system chooses their text color.
- Check the blocks. `highlight` against `paper` has 1.01 to 1 when light and 1.17 to 1 when dark, so light blocks differ from the page by little more than their hue.
- `StoryPicture` shows a graphic at an opacity of 0.85 when dark and 1 when light. This is the only place that asks for the look.

### Named rules

**The Named Color Rule.** Every color comes from the palette by its name and has a light and a dark value. No view contains a color value.

**The One Accent Rule.** `brand` marks a person, a popular story, a link or an action. Titles, teasers and quotes are never in `brand`.

## Typography

**Display font:** New York, the serif of the system
**Body font:** the sans of the system
**Code font:** the monospaced font of the system

The Mac has fixed sizes, because its text styles are made for controls and too small to read. iPhone and iPad use text styles, which follow the reading size that the reader has chosen.

### Hierarchy

| Role | Mac | iPhone and iPad | Used for |
| --- | --- | --- | --- |
| `leadTitle` | 40 bold serif, 32 when narrow | `.largeTitle`, `.title` when narrow, bold serif | Title of the first story |
| `articleTitle` | 32 bold serif | `.title` bold serif | Title of a text post, and of a page that is still loading |
| `pageTitle` | 30 bold serif, 26 when narrow | `.title`, `.title2` when narrow, bold serif | Name of the feed |
| `featureTitle` | 24 bold serif | `.title2` bold serif | Large story between smaller ones, card without a photograph |
| `cardTitle` | 20 semibold serif | `.title3` semibold serif | Card with a photograph, narrow card without one, header of a column |
| `rowTitle` | 17 semibold serif | `.headline` serif | Story in a row, heading in a summary or the privacy policy |
| `columnTitle` | 15 semibold serif | `.subheadline` semibold serif | Story beside an open article |
| `largeQuote` | 23 serif | `.title2` serif | Quote beside the title of a large block |
| `cardQuote` | 19 serif | `.title3` serif | Quote in a card, or below the title of a wide block |
| `quote` | 16 serif | `.callout` serif | Quote beside a photograph, or in a narrow block |
| `smallQuote` | 15 serif | `.subheadline` serif | Quote in a row |
| `reading` | 15 sans | `.callout` | Comments, summaries, text posts, longer teasers, the privacy policy |
| `teaser` | 14 sans | `.subheadline` | A few words below a title |
| `name` | 13 semibold sans | `.subheadline` semibold | Who wrote something |
| `detail` | 13 sans | `.footnote` | Facts and ages |
| `code` | 13 monospaced | `.subheadline` monospaced | Code in comments and posts |

"Narrow" means content below 1,000 points on the Mac and below 560 on iPhone and iPad, or a low screen such as a phone on its side.

Text to read has 3 points of extra line spacing. Teasers and quotes have 2. Numbers in facts and panel buttons have digits of equal width.

### Named rules

**The Two Voices Rule.** Serif is for titles and quotes. Sans is for facts, teasers, comments and controls.

**The Reading Size Rule.** On a touch device, text follows the size that the reader has chosen. With accessibility sizes, titles have no line limit, the pictures in rows and in the column go away, and the front page has one column less.

## Layout

### Spacing

Use the names in `Spacing`: `xSmall`, `small`, `medium`, `large`, `margin`, `xLarge` and `xxLarge`. `margin` is the distance between the edge of a column and its text. `xxLarge` is the distance between the parts of a page.

Text to read is at most 680 points wide and stands in the middle of its column. `readableWidth()` does this. In a block that has padding of its own, the text stays in line with the text outside of it.

### The grid of the front page

`FrontPageLayout` in `Stories/FrontPage.swift` calculates everything from the width of the page.

| What | Rule |
| --- | --- |
| Side margin | 16 below 500 points of page width, 28 below 900, then 40 |
| Content width | At most 1,320 |
| Columns | 1 below 560 points of content width, 2 below 800, then 3 |
| Between columns | 24 below 860 points of content width, then 28 |
| Between sections | 28 with one column, then 40 |
| Shape of a large picture | 1.91 to 1 |
| Picture in a row | 132 by 88, or 84 by 84 with one column |
| Rows side by side | 2, or 1 with one column |

### The rhythm of the front page

`FrontPageSection.swift` turns the order of the feed into sections. The rhythm repeats every 10 stories.

| Columns | One period |
| --- | --- |
| 1 | feature, 2 rows, feature, 3 rows, feature, 2 rows |
| 2 | feature, 2 cards, 4 rows, feature, 2 rows |
| 3 | feature, 3 cards, 6 rows |
| 2 or 3, with too few photographs | feature, 4 rows, feature, 4 rows |

- The first story of the feed is always the lead. It takes the place of the first feature.
- A photograph can bring its story into a feature or a card, but only from the same group of the period. Within a section, the stories keep the order of the feed.
- Cards need photographs: at least 1 besides the lead in the first period, and at least 2 after that.
- The picture of a wide feature changes sides from one to the next.

What a story has to show decides about its place:

| Look | What it is | Large place | Row |
| --- | --- | --- | --- |
| `photo` | At least 400 pixels wide, a shape from 1 to 1 up to 3 to 1, many colors, and no color that covers most of it | The picture | The picture |
| `graphic` | Any other picture, such as a logo, a chart or a title in large letters | Words in a block | The icon of the website, or the graphic if there is no icon |
| `icon` | Only the icon of the website, at least 90 pixels wide | Words in a block | The icon |
| `words` | Nothing | Words in a block | No picture, but a quote or a teaser |

### The article and what is beside it

| Room | Comments and summary |
| --- | --- |
| At least 960 points wide, or 760 when the height is below 500 | They take the place of the other stories in the column beside the article |
| Less, or when the reader has hidden the column | A panel below the article, 45 percent of the height |
| iPhone Duo with a fold inside the window | The article on one side of the fold, the column on the other |
| Compact width, such as an iPhone, and a large iPhone on its side without the column | A sheet of medium or large height, or only a large one on its side. The article behind the medium one can still be scrolled |

The column is 380 points wide on the Mac, and can be changed from 320 to 480. On iPad and iPhone it has 36 percent of the width, and at most 380 points.

### Named rules

**The Still Page Rule.** The website keeps its width and its place when the comments or the summary open. They replace the column, or appear below or in front of the article. They never make it narrower. When the size of a web page has to change, it changes once. A column or a panel slides in front of the page first.

**The Fixed Place Rule.** A place on the front page does not move after it is drawn. Stories wait up to 800 milliseconds for their pictures and words, and appear in groups of 10. What arrives later changes no place. Only a new layout, a refresh or the setting for link previews arranges the page again.

**The Photograph Rule.** A large place takes only a photograph. A story without one is a block with its title and a quote. Without a quote, the teaser takes its place.

## Elevation & Depth

The app is flat. It draws no shadows and no gradients. Depth comes from four tones: `paper`, `surface`, `surfaceMuted` and `highlight`.

The system draws the glass of toolbars, tab bars and floating buttons, and the edge of sheets. The bar above an article has a solid `paper` background, because a web page can have any color. The buttons in front of a web page on a phone have glass with the tint `surface` for the same reason.

### Named rules

**The Flat Rule.** A surface differs from the one below it by its tone. It has no shadow and no border.

## Shapes

Corners get rounder as the element gets larger. The code has no names for them. Those at the top of this file describe their use.

| Radius | Used for |
| --- | --- |
| 4 | Code blocks, the "OP" mark, the initial in a profile |
| 12 | Pictures below 200 points of width, a story in the column, the refresh failure bar |
| 16 | Larger pictures, blocks of features and cards, thread blocks |
| 22 | The block of the lead |

The background below the pointer extends 12 points beyond a story without a block, and its radius is 12 points larger than that of the picture. The icon of a website has 60 percent of the height of its place, and a radius of 22 percent of its own side.

A picture at the edge of the lead block has no corners of its own. The block clips it.

## Components

### Story blocks

The place of a story without a photograph, and of every lead. `StoryBlock` in `Stories/FrontPage.swift`.

- **Color:** `highlight`, with the title and the quote in `ink`, the name in `brand`, and the teaser and the facts in `inkMuted`.
- **Lead:** radius 22. With three columns, a photograph fills one half of the block and the words the other. With less room, the photograph is above the words. The padding is 32 around words alone and 24 beside or below a photograph. With one column it is always 16.
- **Feature:** radius 16 and padding 24. With one column, a feature looks like a card.
- **Card:** radius 16. The padding is 20, or 16 below 320 points of width. Cards side by side are as high as the highest one.
- **Quote:** beside the title when the block is wide and the quote has 80 characters or more, otherwise below. The name of its author follows in `name`.
- **Pointer and press:** an overlay of `ink` at an opacity of 0.05, and 0.1 while pressed.

### Stories with a photograph

- **Style:** no block and no frame. The picture has a radius of 16 in a feature or a card, and 12 in a row.
- **Pointer and press:** a `surfaceMuted` background, 12 points larger than the story.

### Rows

- **Style:** `rowTitle`, then a teaser or a quote, then the facts. The picture is at the trailing edge.
- **With a picture:** a teaser of 2 lines, or none with one column.
- **Without a picture:** the quote in `smallQuote`, with its author right after the last word. Without a quote, a teaser of 3 lines.

### Story facts

The website, the points, the comments and the age, in `detail` and `inkMuted`. `StoryFacts.swift`.

- The points and the number of comments have the symbols `arrowtriangle.up.fill` and `bubble.fill`.
- Points from 300 are in `brand`.
- On the front page, the number of comments is a button. It opens the story with its comments. Its target is larger than its text by 14 points above and below and 12 at the sides.
- When one line is too short, the website gets a line of its own.

### Picture tiles

`StoryPicture.swift`. A picture has its place from the start, in `surface`. It fades in within 0.25 seconds. Icons and initials stand on `highlight`. A story without any picture shows the first letter of its website in `brand`, or the symbol of Ask HN or Show HN. The column beside an article uses these tiles for every story.

### Story column

The other stories beside an article. A story has a `columnTitle` of up to 3 lines, its facts without the website, and a picture of 52 by 52. The open story has a `highlight` background. It is in the middle when the column appears. For the next story, the column scrolls only as far as it takes to show it.

The stories stay behind the comments and the summary, so they are at the same place when these close. The change is a fade of 0.15 seconds.

### Panel buttons

`Window/PanelButtons.swift`. Comments with their number and "Summary" are one group of toggles at the top right. The button for the column is beside them, only where a column fits. A toggle has the tint `ink`, and `inkSubtle` when it is on.

The header of a column has its title in `cardTitle` and its buttons at the trailing edge. When the title does not fit beside them, "Comments" stands there without the number, which the button above still shows. Where not even that fits, the buttons are alone. With accessibility sizes, the buttons are below the title.

On a phone, the same two actions are at the bottom, in front of the article. The bar above the article hides after 24 points of scrolling down and comes back after 16 points up. It stays while the reader is within 80 points of the top.

### Comments

`Panel/CommentRow.swift` and `Panel/ThreadBlock.swift`.

- **Thread:** a comment and all its replies are one `surface` block with a radius of 16, and 12 points between two threads.
- **Reply:** each level moves 12 points to the right and has a line of 1 point in `rule`. The eighth level is the last one that moves.
- **Header:** the author in `name` and `ink`, then the age and the number of replies in `detail` and `inkMuted`, then a menu at the trailing edge.
- **"OP" mark:** `brand` on `highlight`, for comments by the author of the story.
- **Translation:** its progress takes the place of the age, so nothing below moves. With both languages, the original is in `inkMuted` and the translation in `ink`.

### Buttons

- **Filled:** the prominent button of the system in `brand`, with its text in `surface`. Use `filledButtonLabel()`, because the system would write in white. It is for one main action, such as making a summary.
- **Content:** the bordered button of the system, large on iPhone and iPad. Use `contentButtonStyle()`.
- **Words:** a name or a few words without a shape. They are underlined below the pointer and have an opacity of 0.6 while pressed.
- **In front of a web page:** `floatingButtonStyle()`, on iPhone and iPad.
- **Target:** at least 44 points on iPhone and iPad, and 24 on the Mac.

### Waiting, empty and failed

- The front page and the comments show the shapes of their content while they load. Other screens show a progress view with a label.
- Empty and failed screens use the standard view of the system, with a symbol and a title. A failure also has a message, and offers a way out.
- When a refresh fails, the old content stays and a `surface` bar above it says why.

### Navigation

The tab view of the system: a sidebar on the Mac, and a tab bar on iPhone and iPad, where an iPad can also show the sidebar. The five feeds have the symbols `flame`, `clock`, `trophy`, `questionmark.bubble` and `hammer`.

### Motion

Motion explains a change of place or fills a waiting picture. On iPad and iPhone, a column slides in and out within 0.3 seconds, and so does the panel below an article on every device. The Mac moves its column itself. A column, a panel, the header of a phone, the scrolling of the column and the fade of a picture do not animate when the reader has asked for less motion. The short fade between the stories and the comments in the column stays.

## Do's and Don'ts

### Do:

- **Do** take every color from the palette, and give a new one a light and a dark value.
- **Do** use the type roles by what the text is, not by its size.
- **Do** use the names in `Spacing` for new distances.
- **Do** give a picture its final size before it arrives.
- **Do** keep the comments and the summary out of the width of the website.
- **Do** use the parts of the platform for navigation, sheets, menus and forms.
- **Do** keep the roles on Android: the same palette names, a serif for titles and quotes, a sans for the rest, and sizes that follow the reader.
- **Do** make things to press at least 44 points on a touch screen.
- **Do** respect the setting for less motion.

### Don't:

- **Don't** put a graphic, an icon or an empty picture in a large place.
- **Don't** move a story after it is drawn because its picture or its quote arrived late.
- **Don't** show the front page as a list of equal rows.
- **Don't** add shadows, gradients or borders to separate surfaces.
- **Don't** write in `inkSubtle`, and don't use `rule` as a text color.
- **Don't** write in white on `brand`.
- **Don't** put plain glass with green text in front of a web page.
