//
//  BlockSegmenterTests.swift
//  VinContentExtractorTests
//

import Testing
@testable import VinContentExtractor

struct BlockSegmenterTests {

	private func blocks(for html: String) -> [ContentBlock] {
		BlockSegmenter.segment(DocumentCleaner.clean(HTMLParser.parse(html)))
	}

	@Test func splitsParagraphLevelElementsIntoBlocks() {
		let blocks = blocks(for: """
			<body><article class="post"><h1>Title</h1><p>First.</p><ul><li>A</li><li>B</li></ul></article></body>
			""")

		#expect(blocks.map(\.tag) == ["h1", "p", "ul"])
		#expect(blocks.map(\.number) == [1, 2, 3])
		#expect(blocks.allSatisfy { $0.container == "article.post" })
		#expect(blocks[2].text == "A B")
	}

	@Test func groupsLooseTextInsideContainers() {
		let blocks = blocks(for: "<body><div>Some <em>loose</em> text<p>Para</p>more text</div></body>")

		#expect(blocks.map(\.tag) == [ContentBlock.looseTextTag, "p", ContentBlock.looseTextTag])
		#expect(blocks.map(\.text) == ["Some loose text", "Para", "more text"])
	}

	@Test func removesChromeAndHiddenElements() {
		let blocks = blocks(for: """
			<body>
			<header><p>Site header</p></header>
			<nav><p>Menu</p></nav>
			<div role="navigation"><p>Also menu</p></div>
			<div hidden><p>Hidden</p></div>
			<div style="display: none"><p>Also hidden</p></div>
			<script>var x = 1;</script>
			<article><header><h1>Kept header</h1></header><p>Body</p></article>
			<footer><p>Site footer</p></footer>
			</body>
			""")

		#expect(blocks.map(\.text) == ["Kept header", "Body"])
	}

	@Test func measuresLinkDensity() throws {
		let blocks = blocks(for: #"<body><p><a href="/a">Link text</a></p><p>Plain text</p></body>"#)

		#expect(try #require(blocks.first).linkDensity == 1)
		#expect(try #require(blocks.last).linkDensity == 0)
	}

	@Test(arguments: [
		(#"<a href="/tech/1042"><img src="a.jpg" alt="Story"></a>"#, 1.0),
		(#"<a href="https://example.com/a-story"><img src="a.jpg"></a>"#, 1.0),
		(#"<a href="https://cdn.example.com/a-large.JPG?w=2000"><img src="a.jpg"></a>"#, 0.0),
		(##"<a href="#photo"><img src="a.jpg"></a>"##, 0.0),
		(#"<img src="a.jpg">"#, 0.0),
	])
	func countsImagesLinkingToOtherPagesAsLinks(html: String, expected: Double) throws {
		let block = try #require(blocks(for: "<body><div>\(html)</div></body>").first)

		#expect(block.hasMedia)
		#expect(block.linkDensity == expected)
	}

	@Test func keepsImagesWithoutText() throws {
		let blocks = blocks(for: #"<body><div><img src="a.jpg" alt="A cat"></div><div>   </div></body>"#)
		let image = try #require(blocks.first)

		#expect(blocks.count == 1)
		#expect(image.tag == "img")
		#expect(image.hasMedia)
		#expect(image.mediaDescription == "A cat")
	}

}
