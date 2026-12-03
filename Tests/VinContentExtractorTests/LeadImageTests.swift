//
//  LeadImageTests.swift
//  VinContentExtractorTests
//

import Testing
@testable import VinContentExtractor

struct LeadImageTests {

	private func blocks(for html: String) -> [ContentBlock] {
		BlockSegmenter.segment(DocumentCleaner.clean(HTMLParser.parse(html)))
	}

	@Test(arguments: [
		("https://example.com/uploads/2026/11/Photo.png?resize=1200,628", "photo.png"),
		("https://i0.wp.com/example.com/uploads/photo-1024x768.jpg?w=640&ssl=1", "photo.jpg"),
		("https://cdn.example.com/uploads/photo-1152x648-1796248048.jpg", "photo.jpg"),
		("/uploads/photo.webp", "photo.webp"),
	])
	func fileKeysIgnoreHostQueryAndSizeSuffix(url: String, expected: String) {
		#expect(ImageMatcher.fileKey(for: url) == expected)
	}

	@Test func fileKeyRejectsDataURLs() {
		#expect(ImageMatcher.fileKey(for: "data:image/gif;base64,R0lGOD") == nil)
	}

	@Test func restoresOpenGraphImageAboveFirstParagraph() {
		let blocks = blocks(for: """
			<body><div class="post">
			<h1>Title</h1>
			<p>By Author</p>
			<figure><img src="https://cdn.example.com/hero-1024x768.jpg" alt=""></figure>
			<p>First paragraph.</p><p>Second paragraph.</p>
			</div></body>
			""")
		let selected = blocks.filter { [1, 4, 5].contains($0.number) }
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: selected, imageURL: "https://example.com/hero.jpg?w=1200")

		// The image goes back in its original place, after the selected title.
		#expect(result.map(\.number) == [1, 3, 4, 5])
	}

	@Test func restoresOpenGraphImageAndCaptionBelowSelectedDek() {
		// The shape of a Verge article, where the dek and byline sit above the hero image.
		let paragraph = "<p>\(String(repeating: "A sentence from the body of the article. ", count: 3))</p>"
		let blocks = blocks(for: """
			<body>
			<div class="headline"><h1>Title</h1><p>A dek that sums up the story in a sentence.</p></div>
			<div class="byline">by Author</div>
			<div class="hero"><img src="https://cdn.example.com/hero.jpg?w=2400" alt="hero"></div>
			<div><figcaption><em>The phone has 12 replaceable parts.</em></figcaption> <div class="media-caption"><cite>Photo: Someone</cite></div></div>
			<div class="article-body">\(paragraph)\(paragraph)</div>
			</body>
			""")
		let selected = blocks.filter { [2, 7, 8].contains($0.number) }
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: selected, imageURL: "https://cdn.example.com/hero.jpg?w=1200")

		#expect(blocks.count == 8)
		#expect(result.map(\.number) == [2, 4, 5, 6, 7, 8])
	}

	@Test func addsRepeatedCaptionOnce() {
		let blocks = blocks(for: """
			<body><div class="post">
			<div class="lightbox"><img src="hero.jpg"></div>
			<div class="caption-content">A caption.</div><div class="caption-content">A caption.</div>
			<p>First.</p>
			</div></body>
			""")
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: [blocks[3]], imageURL: "https://example.com/hero.jpg")

		#expect(result.map(\.number) == [1, 2, 4])
	}

	@Test(arguments: [
		("l-intro-1794833364.jpg", "intro-1794833364.jpg", true),
		("intro-1794833364-large.jpg", "intro-1794833364.jpg", true),
		("intro-1794833364.sm.jpg", "intro-1794833364.jpg", true),
		("intro-1794833364.webp", "intro-1794833364.jpg", false),
		("image-1.jpg", "1.jpg", false),
		("a-longer-prefix-intro-1794833364.jpg", "intro-1794833364.jpg", false),
		("lintro-1794833364.jpg", "intro-1794833364.jpg", false),
	])
	func sameImageIgnoresShortSizeLabels(key: String, otherKey: String, expected: Bool) {
		#expect(ImageMatcher.isSameImage(key, otherKey) == expected)
		#expect(ImageMatcher.isSameImage(otherKey, key) == expected)
	}

	@Test func restoresOpenGraphImageWithSizeLabelAboveWidget() {
		// The shape of a Jalopnik article, where og:image names a labeled size of the hero
		// and a widget sits between the hero and the first paragraph.
		let paragraph = "<p>\(String(repeating: "A sentence from the body of the article. ", count: 3))</p>"
		let blocks = blocks(for: """
			<body><article class="news-post">
			<div class="news-article"><h1>Title</h1></div>
			<div class="slide-key image-holder"><picture><img src="https://example.com/img/intro-1794833364.jpg" alt="A bike"></picture>
			<a class="gallery-image-credit" href="https://commons.wikimedia.org/">Someone / Wikimedia Commons</a></div>
			<div class="add-on-google-heading">Add Example on Google:</div>
			<div class="columns-holder">\(paragraph)\(paragraph)</div>
			</article></body>
			""")
		let selected = blocks.filter { [5, 6].contains($0.number) }
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: selected, imageURL: "https://example.com/img/l-intro-1794833364.jpg")

		#expect(blocks.count == 6)
		#expect(result.map(\.number) == [2, 5, 6])
	}

	@Test func keepsAdjacentImageWithoutOpenGraph() {
		let blocks = blocks(for: #"<body><div class="post"><figure><img src="a.jpg"></figure><p>First.</p></div></body>"#)
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: [blocks[1]], imageURL: nil)

		#expect(result.map(\.number) == [1, 2])
	}

	@Test func ignoresAdjacentImageInAnotherContainer() {
		let blocks = blocks(for: #"<body><div class="ad"><img src="ad.jpg"></div><div class="post"><p>First.</p></div></body>"#)
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: [blocks[1]], imageURL: nil)

		#expect(result.map(\.number) == [2])
	}

	@Test func leavesSelectionAloneWhenLeadImageIsAlreadyIncluded() {
		let blocks = blocks(for: #"<body><div class="post"><figure><img src="other.jpg"></figure><p>First.</p><figure><img src="hero.jpg"></figure></div></body>"#)
		let selected = [blocks[1], blocks[2]]
		let result = ContentExtractor.includingLeadImage(in: blocks, selected: selected, imageURL: "https://example.com/hero.jpg")

		#expect(result.map(\.number) == [2, 3])
	}

	@Test func removesHeadingThatContainsTitle() {
		let blocks = blocks(for: "<h1>Daily: November 24 – Big news today</h1><p>Body</p>")

		#expect(ContentExtractor.refine(blocks, title: "November 24 – Big news today").map(\.tag) == ["p"])
		#expect(ContentExtractor.refine(blocks, title: "News").map(\.tag) == ["h1", "p"])
	}

}
