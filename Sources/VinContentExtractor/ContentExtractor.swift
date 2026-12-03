//
//  ContentExtractor.swift
//  VinContentExtractor
//

import Foundation

/// Extracts the main content of a web page using Apple's on-device language model.
///
/// Extraction works in stages:
/// 1. The HTML is parsed and article metadata is read from `<meta>` tags and JSON-LD.
/// 2. Elements that are never content, like scripts, forms, and navigation, are removed.
/// 3. The remaining page is split into paragraph-sized blocks.
/// 4. The language model reads a short preview of every block and picks out the article.
/// 5. The chosen blocks are written back out as clean HTML with absolute URLs.
///
/// ```swift
/// let extractor = ContentExtractor()
/// if let article = try await extractor.extract(html: html, url: pageURL) {
///     print(article.title, article.content)
/// }
/// ```
public struct ContentExtractor: Sendable {

	/// Whether the on-device language model is ready to use. This is `false` on devices
	/// that don't support Apple Intelligence, when it's turned off, or while the model downloads.
	public static var isAvailable: Bool {
		BlockClassifier.isAvailable
	}

	public init() {}

	/// Extracts the main content from a page.
	///
	/// - Parameters:
	///   - html: The page's HTML.
	///   - url: The page's URL, used to make relative links and image sources absolute.
	/// - Returns: The extracted content, or `nil` if the page has no main content.
	/// - Throws: `ContentExtractorError.modelUnavailable` if the language model can't be used,
	///   or an error from the language model.
	@concurrent
	public func extract(html: String, url: URL? = nil) async throws -> ExtractedContent? {
		let document = HTMLParser.parse(html)
		let metadata = MetadataExtractor.extract(from: document)
		let root = DocumentCleaner.clean(document)
		let blocks = BlockSegmenter.segment(root)

		guard !blocks.isEmpty else {
			return nil
		}

		let classifier = BlockClassifier()
		let classifiedNumbers = try await classifier.mainContentBlockNumbers(in: blocks, title: metadata.title)
		let selectedNumbers = Self.extendingArticleBody(in: blocks, selected: classifiedNumbers)
		// The title heading is removed before looking for the lead image, since the hero
		// image often sits between the title and the first paragraph.
		let refinedBlocks = Self.refine(Self.fillingGaps(in: blocks, selected: selectedNumbers), title: metadata.title)
		let selectedBlocks = Self.includingLeadImage(in: blocks, selected: refinedBlocks, imageURL: metadata.imageURL)

		guard !selectedBlocks.isEmpty else {
			return nil
		}

		let assembler = ContentAssembler(pageURL: url, baseHref: metadata.baseHref)
		let textContent = selectedBlocks.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n")

		return ExtractedContent(
			title: metadata.title,
			content: assembler.html(for: selectedBlocks),
			textContent: textContent,
			excerpt: metadata.excerpt ?? selectedBlocks.first { $0.tag == "p" && !$0.text.isEmpty }?.text,
			byline: metadata.byline,
			direction: metadata.direction,
			siteName: metadata.siteName,
			language: metadata.language,
			publishedDate: metadata.publishedDate
		)
	}

}

// MARK: - Selection Cleanup

extension ContentExtractor {

	/// Adds the paragraphs the model left out next to the selected ones in the article body.
	///
	/// The model sometimes replies with a range that stops early, such as `5-15` when the body
	/// runs on to block 18, cutting the article off after its first paragraph. Starting at each
	/// selected block in the article body's container, the prose that follows or precedes it in
	/// the same container is added. Headings and images are stepped over so the walk can reach
	/// the prose beyond them, and `fillingGaps(in:selected:)` adds them back afterwards. The walk
	/// stops at a block in another container or at one that isn't prose, such as a link box.
	static func extendingArticleBody(in blocks: [ContentBlock], selected: Set<Int>) -> Set<Int> {
		guard let body = articleBody(in: blocks.filter { selected.contains($0.number) }) else {
			return selected
		}

		func isStructural(_ block: ContentBlock) -> Bool {
			block.linkDensity < 0.5 && (block.isHeading || (block.hasMedia && block.text.count < 200))
		}

		var extended = selected
		for index in blocks.indices where selected.contains(blocks[index].number) && blocks[index].container == body.container {
			for step in [-1, 1] {
				var next = index + step
				while blocks.indices.contains(next), blocks[next].container == body.container {
					let block = blocks[next]
					if proseLength(of: block) > 0 {
						extended.insert(block.number)
					} else if !isStructural(block) && !selected.contains(block.number) {
						break
					}
					next += step
				}
			}
		}
		return extended
	}

	/// Returns the selected blocks in document order, also including a heading or image
	/// that sits alone between two selected blocks. The model sometimes skips these
	/// because their previews are short, but they almost always belong to the article.
	static func fillingGaps(in blocks: [ContentBlock], selected: Set<Int>) -> [ContentBlock] {
		blocks.indices.compactMap { index in
			let block = blocks[index]
			if selected.contains(block.number) {
				return block
			}

			guard index > blocks.startIndex, index < blocks.endIndex - 1,
				  selected.contains(blocks[index - 1].number),
				  selected.contains(blocks[index + 1].number) else {
				return nil
			}

			let isShortStructuralBlock = block.isHeading || (block.hasMedia && block.text.count < 200)
			return isShortStructuralBlock && block.linkDensity < 0.5 ? block : nil
		}
	}

	/// Adds the article's lead image, and its caption, when it sits above the selected text.
	///
	/// Hero images usually come right before the first paragraph, often without alt text,
	/// so the model sees nothing but "image" and leaves them out. The image that matches
	/// the page's `og:image` is restored first, looking as far down as the start of the
	/// article body, since a selected dek or byline often sits above the hero. Failing that,
	/// an image directly above the first selected paragraph, in the same container, is kept.
	/// Headings are skipped when finding the first paragraph, since the hero often sits
	/// between the title and the text.
	static func includingLeadImage(in blocks: [ContentBlock], selected: [ContentBlock], imageURL: String?) -> [ContentBlock] {
		guard let anchor = selected.first(where: { !$0.isHeading }),
			  let anchorIndex = blocks.firstIndex(where: { $0.number == anchor.number }) else {
			return selected
		}

		func isStandaloneImage(_ block: ContentBlock) -> Bool {
			block.hasMedia && block.text.count < 300 && block.linkDensity < 0.5
		}

		let selectedNumbers = Set(selected.map(\.number))
		let bodyStartIndex = articleBody(in: selected).flatMap { body in
			blocks.firstIndex { $0.container == body.container && selectedNumbers.contains($0.number) }
		}
		let searchEndIndex = max(anchorIndex, bodyStartIndex ?? anchorIndex)
		let leadingBlocks = blocks[..<searchEndIndex].filter { !selectedNumbers.contains($0.number) }
		var leadImage: ContentBlock?

		if let imageURL {
			if selected.contains(where: { ImageMatcher.block($0, contains: imageURL) }) {
				return selected
			}
			leadImage = leadingBlocks.last { isStandaloneImage($0) && ImageMatcher.block($0, contains: imageURL) }
		}

		if leadImage == nil, anchorIndex > blocks.startIndex {
			let previous = blocks[anchorIndex - 1]
			if !selectedNumbers.contains(previous.number), isStandaloneImage(previous), previous.container == anchor.container {
				leadImage = previous
			}
		}

		guard let leadImage, let leadImageIndex = blocks.firstIndex(where: { $0.number == leadImage.number }) else {
			return selected
		}

		// Bring along the caption and credit lines that follow the image, once each, since some
		// pages repeat the caption for a lightbox.
		var captionTexts = Set(selected.map(\.text))
		let captions = blocks[(leadImageIndex + 1)...]
			.prefix { !selectedNumbers.contains($0.number) && isCaption($0) }
			.filter { captionTexts.insert($0.text).inserted }

		// Keep the image in its original position relative to any selected headings.
		var result = selected
		let insertionIndex = result.firstIndex { $0.number > leadImage.number } ?? result.endIndex
		result.insert(contentsOf: [leadImage] + captions, at: insertionIndex)
		return result
	}

	/// Whether a block is a short caption or credit line, inside a `figcaption` or a container named for captions.
	private static func isCaption(_ block: ContentBlock) -> Bool {
		guard !block.hasMedia, !block.isHeading, !block.text.isEmpty, block.text.count < 300, block.linkDensity < 0.5 else {
			return false
		}
		// The segmenter always names `figcaption` containers, so this covers both cases.
		return block.container.lowercased().contains("caption")
	}

	/// Tidies the selection: drops footer content and link boxes the model let through and text
	/// repeated on the page, removes a leading heading that repeats the title, since readers show
	/// the title separately, and trims page chrome from the edges.
	static func refine(_ blocks: [ContentBlock], title: String?) -> [ContentBlock] {
		let cleaned = droppingRepeatedText(of: droppingLinkBoxes(of: droppingTrailingBlocks(of: blocks)))
		var blocks = trimmingEdges(of: cleaned[...])

		if let first = blocks.first, first.isHeading, let title, isSameTitle(first.text, title) {
			blocks = blocks.dropFirst()
		}

		return Array(blocks)
	}

	/// Whether a heading repeats the title. Sites often add or drop a series name in one of
	/// them, such as "Daily: November 24 – Story" for a title of "November 24 – Story".
	private static func isSameTitle(_ heading: String, _ title: String) -> Bool {
		let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
		let (shorter, longer) = heading.count < title.count ? (heading, title) : (title, heading)
		// Require most of the longer text to match so a short heading like "News" doesn't count.
		guard shorter.count * 2 >= longer.count else {
			return false
		}
		return longer.range(of: shorter, options: options) != nil
	}

	/// Drops selected blocks after the end of the article body that aren't prose, such as
	/// "More stories" cards, popular-story lists, bylines, and timestamps.
	///
	/// The model classifies a page in chunks without seeing the others, so a chunk that holds
	/// only footer content often has much of it marked as content anyway. The container with the
	/// most non-link text is taken as the article body. If the blocks selected after its last
	/// block have a real share of prose, they're kept as a later part of the article. Otherwise
	/// only their sentence-length text, such as footnotes, is kept.
	static func droppingTrailingBlocks(of blocks: [ContentBlock]) -> [ContentBlock] {
		guard let body = articleBody(in: blocks),
			  let lastBodyIndex = blocks.lastIndex(where: { $0.container == body.container }) else {
			return blocks
		}

		let tail = blocks[(lastBodyIndex + 1)...]
		let tailProse = tail.reduce(0) { $0 + proseLength(of: $1) }
		guard tailProse < body.prose / 4 else {
			return blocks
		}
		return Array(blocks[...lastBodyIndex]) + tail.filter { proseLength(of: $0) > 0 }
	}

	/// Drops boxes of links the model let through, such as a "Related" list set between the
	/// article's paragraphs, along with a heading that introduces one.
	///
	/// Only text blocks outside the article body's container are dropped, so a list of links
	/// that's part of the article itself is kept.
	static func droppingLinkBoxes(of blocks: [ContentBlock]) -> [ContentBlock] {
		guard let body = articleBody(in: blocks) else {
			return blocks
		}

		func isLinkBox(_ block: ContentBlock) -> Bool {
			!block.hasMedia && block.linkDensity > 0.5 && block.container != body.container
		}

		return blocks.indices.compactMap { index in
			let block = blocks[index]
			let next = blocks.index(after: index) < blocks.endIndex ? blocks[blocks.index(after: index)] : nil
			let introducesLinkBox = block.isHeading && next.map { $0.container == block.container && isLinkBox($0) } == true
			return isLinkBox(block) || introducesLinkBox ? nil : block
		}
	}

	/// Drops blocks that repeat the text of an earlier block, such as a dek that a page renders
	/// twice for different screen sizes.
	static func droppingRepeatedText(of blocks: [ContentBlock]) -> [ContentBlock] {
		var seenText = Set<String>()
		return blocks.filter { block in
			// Short text like a "Photos" label or a section break can legitimately repeat.
			guard !block.hasMedia, block.text.count >= 40 else {
				return true
			}
			return seenText.insert(block.text).inserted
		}
	}

	/// The container holding the most prose, taken as the article body, along with the length of that prose.
	/// Returns `nil` if there's no prose, or if it's mostly in an unnamed container, which says nothing
	/// about where a block sits.
	private static func articleBody(in blocks: some Collection<ContentBlock>) -> (container: String, prose: Double)? {
		var proseByContainer = [String: Double]()
		for block in blocks {
			proseByContainer[block.container, default: 0] += proseLength(of: block)
		}

		guard let (container, prose) = proseByContainer.max(by: { $0.value < $1.value }), prose > 0, !container.isEmpty else {
			return nil
		}
		return (container, prose)
	}

	/// The length of a block's text that isn't inside links, counting only sentence-length text.
	/// Headings, bylines, and timestamps are left out so a stack of story cards doesn't add up to prose.
	private static func proseLength(of block: ContentBlock) -> Double {
		let length = Double(block.text.count) * (1 - block.linkDensity)
		return length >= 80 && !block.isHeading ? length : 0
	}

	/// Drops short blocks at the end of the selection that sit outside the article's main
	/// containers, such as a copyright line, along with any headings left with nothing after them.
	private static func trimmingEdges(of blocks: ArraySlice<ContentBlock>) -> ArraySlice<ContentBlock> {
		var containerCounts = [String: Int]()
		for block in blocks {
			containerCounts[block.container, default: 0] += 1
		}
		// A container is minor if it holds only a few of the selected blocks and isn't the main one.
		let minimumCount = min(max(3, blocks.count / 10), containerCounts.values.max() ?? 0)

		var blocks = blocks
		while let last = blocks.last {
			let isStrayChrome = !last.hasMedia && last.text.count < 200 && containerCounts[last.container, default: 0] < minimumCount
			guard last.isHeading || isStrayChrome else {
				break
			}
			blocks = blocks.dropLast()
		}
		return blocks
	}

}
