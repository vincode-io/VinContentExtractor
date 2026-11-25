//
//  BlockSelectionTests.swift
//  VinContentExtractorTests
//

import Testing
@testable import VinContentExtractor

struct BlockSelectionTests {

	@Test(arguments: [
		("3, 4, 5", Set([3, 4, 5])),
		("2-4, 7", Set([2, 3, 4, 7])),
		("2–4", Set([2, 3, 4])),
		("[1], [3]", Set([1, 3])),
		("1-50", Set(1...10)),
		("0, 11, 5", Set([5])),
		("none", Set<Int>()),
		("None.", Set<Int>()),
	])
	func parsesReplies(reply: String, expected: Set<Int>) {
		#expect(BlockSelectionParser.numbers(in: reply, validNumbers: 1...10) == expected)
	}

	@Test func rejectsRepliesWithoutNumbers() {
		#expect(BlockSelectionParser.numbers(in: "Sorry, I can't help with that.", validNumbers: 1...10) == nil)
	}

	@Test func chunksStayWithinBudget() {
		let blocks = BlockSegmenter.segment(HTMLParser.parse(String(repeating: "<p>\(String(repeating: "word ", count: 40))</p>", count: 30)))
		let chunks = BlockPrompt.chunks(of: blocks, characterBudget: 1_000)

		#expect(chunks.count > 1)
		#expect(chunks.flatMap { $0.map(\.number) } == blocks.map(\.number))
		for chunk in chunks {
			#expect(chunk.map { BlockPrompt.line(for: $0).count + 1 }.reduce(0, +) <= 1_000)
		}
	}

	@Test func fillsSingleHeadingGaps() {
		let blocks = BlockSegmenter.segment(HTMLParser.parse("<p>One</p><h2>Heading</h2><p>Two</p><h2>End</h2><p>Ad</p>"))
		let selected = ContentExtractor.fillingGaps(in: blocks, selected: [1, 3])

		#expect(selected.map(\.number) == [1, 2, 3])
	}

	@Test func removesLeadingHeadingMatchingTitle() {
		let blocks = BlockSegmenter.segment(HTMLParser.parse("<h1>The Title</h1><p>Body</p>"))

		#expect(ContentExtractor.refine(blocks, title: "the title").map(\.tag) == ["p"])
		#expect(ContentExtractor.refine(blocks, title: "Other").map(\.tag) == ["h1", "p"])
	}

	@Test func promptLinesDescribeBlocks() throws {
		let blocks = BlockSegmenter.segment(HTMLParser.parse(#"<div class="nav"><p><a href="/">Home</a></p></div><img src="a.jpg" alt="Chart">"#))

		#expect(BlockPrompt.line(for: try #require(blocks.first)) == "[1] p in div.nav (mostly links): Home")
		#expect(BlockPrompt.line(for: try #require(blocks.last)) == "[2] img: image: Chart")
	}

}
