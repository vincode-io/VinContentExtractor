//
//  ContentBlock.swift
//  VinContentExtractor
//

import Foundation

/// A paragraph-sized piece of a page that is classified as main content or not.
struct ContentBlock {
	/// The tag used for a run of loose text and inline elements that isn't wrapped in a block element.
	static let looseTextTag = "text"

	/// The block's position in document order, starting at 1. Shown to the model.
	let number: Int
	/// The tag that best describes the block, such as `p`, `h2`, or `img`.
	let tag: String
	/// The nodes that make up the block. Usually one element, or a run of loose inline nodes.
	let nodes: [HTMLNode]
	/// A short description of the container the block sits in, such as `article.post-body`.
	let container: String
	/// The block's decoded text with whitespace collapsed.
	let text: String
	/// The fraction of the text that is inside links.
	let linkDensity: Double
	/// The alt text of the first image, if the block contains media.
	let mediaDescription: String?
	let hasMedia: Bool

	var isHeading: Bool {
		HTMLElements.headings.contains(tag)
	}
}
