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
		let selectedNumbers = try await classifier.mainContentBlockNumbers(in: blocks, title: metadata.title)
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

	/// Adds the article's lead image when it sits above the selected text.
	///
	/// Hero images usually come right before the first paragraph, often without alt text,
	/// so the model sees nothing but "image" and leaves them out. The image that matches
	/// the page's `og:image` is restored first. Failing that, an image directly above the
	/// first selected paragraph, in the same container, is kept. Headings are skipped when
	/// finding the first paragraph, since the hero often sits between the title and the text.
	static func includingLeadImage(in blocks: [ContentBlock], selected: [ContentBlock], imageURL: String?) -> [ContentBlock] {
		guard let anchor = selected.first(where: { !$0.isHeading }),
			  let anchorIndex = blocks.firstIndex(where: { $0.number == anchor.number }) else {
			return selected
		}

		func isStandaloneImage(_ block: ContentBlock) -> Bool {
			block.hasMedia && block.text.count < 300 && block.linkDensity < 0.5
		}

		let selectedNumbers = Set(selected.map(\.number))
		let leadingBlocks = blocks[..<anchorIndex].filter { !selectedNumbers.contains($0.number) }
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

		guard let leadImage else {
			return selected
		}

		// Keep the image in its original position relative to any selected headings.
		var result = selected
		let insertionIndex = result.firstIndex { $0.number > leadImage.number } ?? result.endIndex
		result.insert(leadImage, at: insertionIndex)
		return result
	}

	/// Tidies the edges of the selection: removes a leading heading that repeats the title,
	/// since readers show the title separately, and trims page chrome the model let through.
	static func refine(_ blocks: [ContentBlock], title: String?) -> [ContentBlock] {
		var blocks = trimmingEdges(of: droppingTrailingBlocks(of: blocks)[...])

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
		var proseByContainer = [String: Double]()
		for block in blocks {
			proseByContainer[block.container, default: 0] += proseLength(of: block)
		}

		// An unnamed container says nothing about where a block sits, so it can't mark the body's end.
		guard let (bodyContainer, bodyProse) = proseByContainer.max(by: { $0.value < $1.value }),
			  bodyProse > 0, !bodyContainer.isEmpty,
			  let lastBodyIndex = blocks.lastIndex(where: { $0.container == bodyContainer }) else {
			return blocks
		}

		let tail = blocks[(lastBodyIndex + 1)...]
		let tailProse = tail.reduce(0) { $0 + proseLength(of: $1) }
		guard tailProse < bodyProse / 4 else {
			return blocks
		}
		return Array(blocks[...lastBodyIndex]) + tail.filter { proseLength(of: $0) > 0 }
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
