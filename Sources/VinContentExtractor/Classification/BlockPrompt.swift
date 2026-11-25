//
//  BlockPrompt.swift
//  VinContentExtractor
//

import Foundation

/// Builds the text the language model sees for a set of blocks.
enum BlockPrompt {

	/// The maximum number of characters of a block's text shown to the model.
	/// The opening of a block is enough to judge what kind of content it is.
	static let previewLength = 140

	/// The most blocks classified in one request. The model loses track of longer lists.
	static let maximumBlocksPerChunk = 20

	static let instructions = """
		You find the main article on a web page. You are given a numbered list of blocks \
		taken from the page in reading order. Each line has the block number, the HTML tag, \
		the container the block is in, and the start of the block's text.

		Main content is the body of the article: its paragraphs, subheadings, lists, quotes, \
		code, tables, and the images and captions that illustrate it.

		Not main content: site navigation and menus, page headers and footers, share buttons, \
		advertisements, newsletter and subscription prompts, cookie notices, links to related \
		or recommended stories, comments, tag lists, and author biographies.

		Reply with only the numbers of the main content blocks, separated by commas. Write a \
		run of consecutive blocks as a range, such as 4-9. If none of the blocks are main \
		content, reply with: none
		"""

	static func prompt(for blocks: some Collection<ContentBlock>, title: String?, totalBlocks: Int) -> String {
		var prompt = ""
		if let title {
			prompt += "Page title: \(title)\n"
		}
		if let first = blocks.first?.number, let last = blocks.map(\.number).last {
			prompt += "Blocks \(first) to \(last) of \(totalBlocks):\n"
		}
		for block in blocks {
			prompt += line(for: block) + "\n"
		}
		return prompt
	}

	/// A single line describing a block, such as `[12] p in article.post: The first sentence…`.
	static func line(for block: ContentBlock) -> String {
		var line = "[\(block.number)] \(block.tag)"
		if !block.container.isEmpty {
			line += " in \(block.container)"
		}
		if block.linkDensity > 0.5 {
			line += " (mostly links)"
		}

		line += ": "
		if block.text.isEmpty {
			line += block.mediaDescription.map { "image: \($0)" } ?? "image"
		} else {
			line += block.text.count > previewLength ? block.text.prefix(previewLength) + "…" : block.text
		}
		return line
	}

	/// Splits blocks into groups whose prompts fit within `characterBudget`.
	static func chunks(of blocks: [ContentBlock], characterBudget: Int) -> [ArraySlice<ContentBlock>] {
		var chunks = [ArraySlice<ContentBlock>]()
		var start = blocks.startIndex
		var length = 0

		for index in blocks.indices {
			let lineLength = line(for: blocks[index]).count + 1
			if (length + lineLength > characterBudget || index - start >= maximumBlocksPerChunk), index > start {
				chunks.append(blocks[start..<index])
				start = index
				length = 0
			}
			length += lineLength
		}

		if start < blocks.endIndex {
			chunks.append(blocks[start...])
		}
		return chunks
	}

}
