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

	/// The shape of a Verge article: a headline, a body split by a related-stories box, then
	/// a popular list and "More in" story cards whose images link to other articles.
	private static let storyCardPageHTML = """
		<div class="headline"><h1>Breach leaked customer emails</h1><p>The company says its vaults weren't compromised.</p></div>
		<div class="article-body">\
		<p>The company says a hacker stole customer names and email addresses after gaining access to its backend systems this month.</p>\
		<p>It began investigating the incident last week, after an attacker gained access to an employee's corporate account and its tokens.</p>\
		<p>The stolen data also included tokens from certain emailed invitation links, which attackers can't use alone to open an account.</p>\
		</div>
		<div class="related"><h3>Related</h3><ul><li><a href="/earlier">An earlier story</a></li></ul></div>
		<div class="article-body"><p>The company also disabled the affected account, rotated internal credentials, and added new detection rules.</p></div>
		<div class="most-popular"><h2>Most Popular</h2><ol><li><a href="/p1">Popular one</a></li><li><a href="/p2">Popular two</a></li></ol></div>
		<div class="more"><h2>More in Tech</h2></div>
		""" + (1...3).map { number in
			"""
			<div class="card-image"><a href="/tech/\(number)"><img src="\(number).jpg" alt="Story \(number)"></a></div>\
			<div class="card-title"><a href="/tech/\(number)">Story \(number)</a></div>\
			<div class="card-meta">Emma Roth, two hours ago</div>
			"""
		}.joined()

	@Test(arguments: [
		// The model's picks on the real page included the popular list and every story card.
		(Set([1, 2, 3, 4, 5, 8]).union(9...20), [2, 3, 4, 5, 8]),
		// It also missed the paragraph after the related box, leaving the cards to follow the body directly.
		(Set([1, 2, 3, 4, 5]).union(9...20), [2, 3, 4, 5]),
	])
	func dropsStoryCardsAfterArticleBody(selected: Set<Int>, expected: [Int]) {
		let blocks = BlockSegmenter.segment(HTMLParser.parse(Self.storyCardPageHTML))
		let refined = ContentExtractor.refine(blocks.filter { selected.contains($0.number) }, title: "Breach leaked customer emails")

		#expect(blocks.count == 20)
		#expect(refined.map(\.number) == expected)
	}

	@Test func keepsTrailingBlocksWithSubstantialProse() {
		let paragraph = "<p>\(String(repeating: "Some words of the article. ", count: 6))</p>"
		let blocks = BlockSegmenter.segment(HTMLParser.parse(#"<div class="body">\#(paragraph)\#(paragraph)</div><div class="part-two">\#(paragraph)</div>"#))

		#expect(ContentExtractor.droppingTrailingBlocks(of: blocks).map(\.number) == [1, 2, 3])
	}

	@Test func dropsRelatedLinkBoxInsideArticleBody() {
		let paragraph = "<p>\(String(repeating: "Some words of the article. ", count: 6))</p>"
		let blocks = BlockSegmenter.segment(HTMLParser.parse("""
			<div class="body">\(paragraph)<ul><li><a href="/a">A source the article links to</a></li></ul></div>
			<div class="related"><h3>Related</h3><ul><li><a href="/b">Another story</a></li><li><a href="/c">One more story</a></li></ul></div>
			<div class="body">\(paragraph)</div>
			"""))

		#expect(ContentExtractor.droppingLinkBoxes(of: blocks).map(\.number) == [1, 2, 5])
	}

	@Test func dropsRepeatedText() {
		let blocks = BlockSegmenter.segment(HTMLParser.parse("""
			<div class="dek"><p>A dek that sums up the story in a sentence or two.</p></div>
			<div class="dek-mobile"><p>A dek that sums up the story in a sentence or two.</p></div>
			<p>* * *</p><p>Body.</p><p>* * *</p>
			"""))

		#expect(ContentExtractor.droppingRepeatedText(of: blocks).map(\.number) == [1, 3, 4, 5])
	}

	@Test func keepsFootnotesAfterArticleBody() {
		let paragraph = "<p>\(String(repeating: "Some words of the article. ", count: 6))</p>"
		let blocks = BlockSegmenter.segment(HTMLParser.parse("""
			<div class="body">\(String(repeating: paragraph, count: 5))</div>
			<div class="footnotes"><ol><li>A footnote that explains one of the points made in the article above in a little more detail.</li></ol></div>
			<div class="next"><p><a href="/next">Next: Another story</a></p></div>
			<div class="footer"><p>© 2026 Example</p></div>
			"""))

		#expect(ContentExtractor.droppingTrailingBlocks(of: blocks).map(\.tag) == ["p", "p", "p", "p", "p", "ol"])
	}

	/// On a Verge article, the model replied with a range that ended at the first body paragraph,
	/// leaving out the rest of the article.
	@Test func extendsSelectionThroughArticleBody() {
		let paragraph = "<p>\(String(repeating: "Some words of the article. ", count: 6))</p>"
		let blocks = BlockSegmenter.segment(HTMLParser.parse("""
			<div class="headline"><h1>The Title</h1><p>A dek that sums up the story in a sentence or two.</p></div>
			<div class="body">\(paragraph)\(paragraph)<h2>Subheading</h2>\(paragraph)</div>
			<div class="follow"><p>\(String(repeating: "Follow topics and authors from this story. ", count: 3))</p></div>
			"""))
		let extended = ContentExtractor.extendingArticleBody(in: blocks, selected: [1, 2, 3])

		#expect(extended == [1, 2, 3, 4, 6])
		#expect(ContentExtractor.fillingGaps(in: blocks, selected: extended).map(\.number) == [1, 2, 3, 4, 5, 6])
	}

	@Test func stopsExtendingAtLinkBox() {
		let paragraph = "<p>\(String(repeating: "Some words of the article. ", count: 6))</p>"
		let linkBox = #"<p><a href="/a">\#(String(repeating: "A long headline for a related story. ", count: 3))</a></p>"#
		let blocks = BlockSegmenter.segment(HTMLParser.parse(#"<div class="body">\#(paragraph)\#(linkBox)\#(paragraph)</div>"#))

		#expect(ContentExtractor.extendingArticleBody(in: blocks, selected: [1]) == [1])
	}

	@Test func promptLinesDescribeBlocks() throws {
		let blocks = BlockSegmenter.segment(HTMLParser.parse(#"<div class="nav"><p><a href="/">Home</a></p></div><img src="a.jpg" alt="Chart">"#))

		#expect(BlockPrompt.line(for: try #require(blocks.first)) == "[1] p in div.nav (mostly links): Home")
		#expect(BlockPrompt.line(for: try #require(blocks.last)) == "[2] img: image: Chart")
	}

}
