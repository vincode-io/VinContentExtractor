//
//  HTMLParserTests.swift
//  VinContentExtractorTests
//

import Testing
@testable import VinContentExtractor

struct HTMLParserTests {

	@Test func parsesNestedElementsAndAttributes() throws {
		let document = HTMLParser.parse(#"<div id="main" class='a b'><p>Hello <b>world</b></p></div>"#)
		let div = try #require(document.firstDescendant { $0.name == "div" })

		#expect(div.attribute("id") == "main")
		#expect(div.attribute("class") == "a b")
		#expect(div.children.first?.name == "p")
		#expect(div.textContent.collapsingWhitespace == "Hello world")
	}

	@Test func decodesAttributeValuesButKeepsRawText() throws {
		let document = HTMLParser.parse(#"<a href="/search?a=1&amp;b=2">Tom &amp; Jerry</a>"#)
		let link = try #require(document.firstDescendant { $0.name == "a" })

		#expect(link.attribute("href") == "/search?a=1&b=2")
		#expect(link.children.first?.rawText == "Tom &amp; Jerry")
		#expect(link.textContent == "Tom & Jerry")
	}

	@Test func voidElementsDoNotCaptureFollowingContent() throws {
		let document = HTMLParser.parse("<p>One<br>Two<img src=a.jpg>Three</p>")
		let paragraph = try #require(document.firstDescendant { $0.name == "p" })

		#expect(paragraph.children.count == 5)
		#expect(paragraph.textContent == "One\nTwoThree")
	}

	@Test func impliedEndTagsCloseParagraphsAndListItems() throws {
		let document = HTMLParser.parse("<p>First<p>Second<ul><li>One<li>Two</ul>")

		#expect(document.descendants(named: "p").map(\.textContent) == ["First", "Second"])
		#expect(document.descendants(named: "li").map(\.textContent) == ["One", "Two"])
		// The list closes the open paragraph rather than nesting inside it.
		#expect(document.firstDescendant { $0.name == "ul" }?.parent?.kind == .document)
	}

	@Test func scriptContentIsNotParsedAsMarkup() throws {
		let document = HTMLParser.parse("<script>if (a < b) { x = '</div>'; }</SCRIPT><p>After</p>")
		let script = try #require(document.firstDescendant { $0.name == "script" })

		#expect(script.children.map(\.rawText).joined() == "if (a < b) { x = '</div>'; }")
		#expect(document.descendants(named: "p").count == 1)
	}

	@Test func skipsCommentsAndDoctype() {
		let document = HTMLParser.parse("<!DOCTYPE html><!-- a <p>comment</p> --><p>Text</p>")

		#expect(document.descendants(named: "p").map(\.textContent) == ["Text"])
	}

	@Test func strayLessThanIsKeptAsText() throws {
		let document = HTMLParser.parse("<p>1 < 2 and 3 > 2</p>")
		let paragraph = try #require(document.firstDescendant { $0.name == "p" })

		#expect(paragraph.textContent == "1 < 2 and 3 > 2")
	}

	@Test func unmatchedEndTagsAreIgnored() {
		let document = HTMLParser.parse("<div><p>Text</span></p></div><p>Next</p>")

		#expect(document.descendants(named: "p").map(\.textContent) == ["Text", "Next"])
	}

}
