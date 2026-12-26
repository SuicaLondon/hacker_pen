import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import HackerPenKit

struct LinkedPageTests {
    private func page(_ head: String, at url: String = "https://example.com/news/story") throws -> LinkedPage {
        LinkedPage(html: "<!doctype html><head>\(head)</head><body>", at: try #require(URL(string: url)))
    }

    @Test func `A page says itself which picture and words belong to it`() throws {
        let page = try page("""
            <title>Not this</title>
            <meta name="description" content="For search engines">
            <meta property="og:description" content="  Tom &amp; Jerry\nare back ">
            <meta property="og:image" content="/pictures/cat.jpg">
            """)
        #expect(page.teaser == "Tom & Jerry are back")
        #expect(page.picture?.absoluteString == "https://example.com/pictures/cat.jpg")
    }

    @Test(arguments: [
        #"<meta name="description" content="Words"><meta name="twitter:image" content="http://example.com/a.png">"#,
        #"<META CONTENT="Words" NAME="Description"><meta property="og:image" content=""><meta property="og:image" content="https://example.com/a.png">"#,
    ])
    func `Older ways to say it count too`(head: String) throws {
        let page = try page(head)
        #expect(page.teaser == "Words")
        #expect(page.picture?.absoluteString == "https://example.com/a.png")
    }

    @Test func `A page can say nothing about itself`() throws {
        #expect(try page("<title>Page</title>") == LinkedPage())
        #expect(try page(#"<meta property="og:image" content="data:image/png;base64,AAAA">"#) == LinkedPage())
    }

    @Test(arguments: [
        (#"<link rel="icon" href="/16.png" sizes="16x16"><link rel="icon" href="/192.png" sizes="192x192">"#, "/192.png"),
        (#"<link rel="icon" href="/512.png" sizes="512x512"><link rel="apple-touch-icon" href="/touch.png">"#, "/touch.png"),
        (#"<link rel="apple-touch-icon" href="/76.png" sizes="76x76"><link rel="apple-touch-icon-precomposed" href="/180.png" sizes="180x180">"#, "/180.png"),
        (#"<link rel="SHORTCUT ICON" href="/any.png"><link rel="icon" href="/a.svg" sizes="any"><link rel="icon" href="/b.ico" sizes="48x48">"#, "/any.png"),
        (#"<link rel="stylesheet" href="/a.css"><link rel="icon" type="image/svg+xml" href="/icon">"#, nil),
        (#"<link rel="icon" href="/192.png" sizes="192x192"><link rel="icon" href="/many.png" sizes="16X16 256X256">"#, "/many.png"),
        // Nobody checks what a page claims.
        (#"<link rel="icon" href="/icon.png" sizes="192x192"><link rel="apple-touch-icon" href="/huge.png" sizes="9223372036854775807x1">"#, "/huge.png"),
    ])
    func `The best icon stands for a website`(head: String, path: String?) throws {
        #expect(try page(head).icon?.path() == path)
    }

    @Test(arguments: [
        ("A fast mail client - ada/mail", "A fast mail client"),
        ("Pictures - big and small - ada/pictures.js", "Pictures - big and small"),
        ("Contribute to ada/mail development by creating an account on GitHub.", nil),
        ("A fast mail client. Contribute to ada/mail development by creating an account on GitHub.", "A fast mail client."),
        ("GitHub Gist: instantly share code, notes, and snippets.", nil),
    ])
    func `A repository has the picture of its owner, and none of what GitHub adds`(description: String, teaser: String?) throws {
        let page = try page(
            """
            <link rel="icon" href="https://github.githubassets.com/favicon.png">
            <meta property="og:description" content="\(description)">
            <meta property="og:image" content="https://opengraph.githubassets.com/1/ada/mail">
            """,
            at: "https://github.com/ada/mail"
        )
        #expect(page.teaser == teaser)
        #expect(page.picture == nil)
        #expect(page.icon?.absoluteString == "https://github.com/ada.png?size=200")
    }

    @Test func `A page can have another address for its files`() throws {
        let page = try page(#"<base href="/app/"><meta property="og:image" content="cat.png"><link rel="icon" href="icon.png">"#)
        #expect(page.picture?.absoluteString == "https://example.com/app/cat.png")
        #expect(page.icon?.absoluteString == "https://example.com/app/icon.png")
    }

    @Test func `Long words about a story end between two of them`() {
        #expect("One, two, three".shortened(to: 8) == "One…")
        #expect("One, two, three".shortened(to: 9) == "One, two…")
        #expect("One  two\nthree".shortened(to: 20) == "One two three")
        #expect(" \n".shortened(to: 20) == nil)
        #expect("“One” and two".shortened(to: 11) == "“One” and…")
        #expect("But we can't do it".shortened(to: 11) == "But we…")
        #expect("---- ----".shortened(to: 5) == nil)
    }

    @Test func `Words without spaces between them end at the limit`() {
        #expect("日本語の長い説明です".shortened(to: 6) == "日本語の長…")
        #expect("iOS 日本語の長い説明です".shortened(to: 10) == "iOS 日本語の長…")
    }

    @Test func `The letters of other languages can have names`() throws {
        let page = try page(#"<meta name="description" content="Le caf&eacute; co&ucirc;te 5&nbsp;&euro;, &Agrave; bient&ocirc;t. It&#146;s &yuml;.">"#)
        #expect(page.teaser == "Le café coûte 5 €, À bientôt. It’s ÿ.")
        #expect(try self.page(#"<meta name="description" content="Un &oelig;uf &plusmn; &frac12;, &bdquo;fertig&ldquo; &sect;5">"#).teaser == "Un œuf ± ½, „fertig“ §5")
    }
}

struct StoryPreviewTests {
    @Test(arguments: [
        ("Projects every programmer should try (2019)", "Projects every programmer should try", nil),
        ("What is a melody? [video]", "What is a Melody", nil),
        ("Tools for software modems", "Tools for software modems - Home", nil),
        ("Show HN: A fast mail client", "A fast mail client", nil),
        ("Modem 1.0", "Modem 1.0 is out: it connects to real modems.", "Modem 1.0 is out: it connects to real modems."),
        ("(2019)", "Words", "Words"),
        (nil, "Words", "Words"),
        ("A title", nil, nil),
    ] as [(String?, String?, String?)])
    func `Words that only repeat the title are no teaser`(title: String?, description: String?, teaser: String?) {
        #expect(StoryPreview.teaser(from: description, for: title) == teaser)
    }
}

struct QuoteTests {
    private func quote(_ html: String) -> String? {
        Quote(from: Comment(id: 1, author: "ada", date: .now, text: RichText(html: html), replyIDs: []))?.text
    }

    private let words = "Everybody can read these words without the others."
    private let others = "Somebody else has written these words about something."

    @Test func `A quote is the first words of its author that say something`() {
        #expect(quote(words) == words)
        #expect(quote("I see.<p>\(words)<p>More.") == words)
        #expect(quote("Yes. \(words) \(words) \(words)") == "Yes. \(words) \(words)")
        #expect(quote("Everybody can read <i>these</i>\nwords without the others.") == words)
    }

    @Test(arguments: ["&gt; $", "&gt; $ $", "<i>$</i>", "<i>$ $</i> No.", "&quot;$&quot;", "“$”", "“$ $” No."])
    func `The words of somebody else are no quote`(mark: String) {
        #expect(quote("\(mark.replacing("$", with: others))<p>\(words)") == words)
        #expect(quote(mark.replacing("$", with: others)) == nil)
    }

    @Test(arguments: ["Mr. Smith", "Philip K. Dick", "J. R. R. Tolkien", "St. Louis", "e.g. Smith", "the U.S. Navy"])
    func `A period inside of a sentence is not its end`(name: String) {
        let long = "nobody who has ever worked there would say anything like that about \(name)"
        #expect(quote("In my opinion, \(long), who has done more for this company than all of the others who came after that.") == nil)
    }

    @Test(arguments: [
        "Thanks!",
        "<pre><code>This is long enough to say something about a story.</code></pre>",
        "and this goes on in the middle of a sentence that began elsewhere.",
        "- This is an item of a list, which needs the others around it.",
        "1. This is an item of a list, which needs the others around it.",
        "There are three things that everybody should know about this:",
        "This is only a link with some words before it, https://example.com/a.",
        "This has a note at the end that nobody can find here, see below [1].",
        "This sentence is much too long to stand beside a title, because it goes on and on, with one thought after the other, until nobody remembers how it began.",
        "",
    ])
    func `Some comments have no words to quote`(html: String) {
        #expect(quote(html) == nil)
    }

    @Test func `Better sentences can come later`() {
        #expect(quote("See https://example.com for the details. \(words)") == words)
        #expect(quote("Look at this:<p>\(words)") == words)
    }

    @Test func `A quote does not need the sentence before it`() {
        let answer = "It is really popular now, and that is no surprise to me."
        #expect(quote(answer) == answer)
        #expect(quote("Dungeon Crawler Carl!<p>\(answer)") == nil)
        #expect(quote("&gt; What a story<p>\(answer)<p>\(words)") == words)
        #expect(quote("Look at https://example.com first. That's what I would do before anything else. \(words)") == words)
    }

    @Test(arguments: ["However,", "Which means that", "Because", "No,"])
    func `A sentence that goes on with a thought is no quote`(start: String) {
        let sentence = "\(start) nobody has ever used the new version with real files."
        #expect(quote("Look at https://example.com first. \(sentence)") == nil)
        #expect(quote("Look at https://example.com first. \(sentence) \(words)") == words)
    }

    @Test func `Marks around important words disappear`() {
        #expect(quote("A program that is __very, very__ large is a _bad_ one.") == "A program that is very, very large is a bad one.")
        for text in ["The name of the function is read_all_bytes, or *read_all*.", "Every class in Python can have its own __init__ method."] {
            #expect(quote(text) == text)
        }
    }

    @Test func `Quotation marks inside of a quote are single`() {
        #expect(quote("They call it &quot;progress&quot;, but nobody has asked for it.") == "They call it ‘progress’, but nobody has asked for it.")
        #expect(quote("They call it “progress”, but nobody has asked for it.") == "They call it ‘progress’, but nobody has asked for it.")
        #expect(quote("&quot;Nobody has asked for it&quot; is what they say every time.") == "‘Nobody has asked for it’ is what they say every time.")
    }
}

struct FrontPageSectionTests {
    private func stories(_ count: Int) -> [Story] {
        (0..<count).map { Story.placeholder(at: $0) }
    }

    /// The kind of every section and the places that its stories have in the feed.
    private func sections(_ count: Int, columns: Int, photos: Set<Int> = []) -> [String] {
        let stories = stories(count)
        let photoIDs = Set(stories.indices.filter(photos.contains).map { stories[$0].id })
        return FrontPageSection.sections(of: stories, columns: columns) { photoIDs.contains($0.id) ? .photo : .words }.map { section in
            let places = section.stories.map { story in stories.firstIndex { $0.id == story.id }! }
            return "\(section.kind) \(places.map(String.init).joined(separator: " "))"
        }
    }

    @Test func `Sections follow a rhythm for every width`() {
        #expect(sections(10, columns: 1) == ["lead 0", "rows 1 2", "feature 3", "rows 4 5 6", "feature 7", "rows 8 9"])
        #expect(sections(11, columns: 2, photos: [1]) == ["lead 0", "cards 1 2", "rows 3 4 5 6", "feature 7", "rows 8 9", "feature 10"])
        #expect(sections(12, columns: 3, photos: [1]) == ["lead 0", "cards 1 2 3", "rows 4 5 6 7 8 9", "feature 10", "rows 11"])
        #expect(sections(0, columns: 3).isEmpty)
    }

    @Test func `Photographs bring their stories into the large places`() {
        #expect(sections(20, columns: 3, photos: [5, 8, 9, 12, 19]) == [
            "lead 0", "cards 5 8 9", "rows 1 2 3 4 6 7", "feature 12", "cards 10 11 19", "rows 13 14 15 16 17 18",
        ])
        #expect(sections(10, columns: 2, photos: [6, 9]) == ["lead 0", "cards 1 6", "rows 2 3 4 5", "feature 9", "rows 7 8"])
        #expect(sections(10, columns: 1, photos: [5, 6]) == ["lead 0", "rows 1 2", "feature 5", "rows 3 4 6", "feature 7", "rows 8 9"])
    }

    @Test(arguments: 2...3) func `Cards need a photograph`(columns: Int) {
        #expect(sections(10, columns: columns, photos: [0]) == ["lead 0", "rows 1 2 3 4", "feature 5", "rows 6 7 8 9"])
        // The only one is for a single story.
        #expect(sections(20, columns: columns, photos: [13]).suffix(4) == [
            "feature 13", "rows 10 11 12 14", "feature 15", "rows 16 17 18 19",
        ])
    }

    @Test func `Sections of the same kind have numbers`() {
        let sections = FrontPageSection.sections(of: stories(20), columns: 1) { _ in nil }
        #expect(sections.filter { $0.kind == .feature }.map(\.number) == [0, 1, 2, 3, 4])
        #expect(sections.filter { $0.kind == .rows }.map(\.number) == [0, 1, 2, 3, 4, 5])
    }

    @Test(arguments: 1...3)
    func `More stories never move those before them`(columns: Int) {
        let photos: Set = [2, 8, 11, 19, 25, 33]
        let page = sections(20, columns: columns, photos: photos)
        #expect(Array(sections(40, columns: columns, photos: photos).prefix(page.count)) == page)
    }

    @Test(arguments: 1...3)
    func `Every story has one place`(columns: Int) {
        let sections = FrontPageSection.sections(of: stories(27), columns: columns) { $0.id.isMultiple(of: 3) ? .photo : .graphic }
        #expect(sections.flatMap(\.stories).map(\.id).sorted() == stories(27).map(\.id).sorted())
        #expect(Set(sections.map(\.id)).count == sections.count)
        #expect(sections.filter { [.lead, .feature].contains($0.kind) }.allSatisfy { $0.stories.count == 1 })
    }
}
