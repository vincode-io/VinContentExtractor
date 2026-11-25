//
//  BlockSegmenter.swift
//  VinContentExtractor
//

import Foundation

/// Flattens a cleaned document into an ordered list of `ContentBlock`s.
///
/// Paragraph-level elements (`p`, headings, lists, tables, figures, and so on) become
/// one block each. Generic containers such as `div` and `section` are descended into,
/// and any loose text or inline elements directly inside them are grouped into a block.
struct BlockSegmenter {

	private(set) var blocks = [ContentBlock]()

	static func segment(_ root: HTMLNode) -> [ContentBlock] {
		var segmenter = BlockSegmenter()
		segmenter.visitChildren(of: root, container: describe(root))
		return segmenter.blocks
	}

	private mutating func visitChildren(of node: HTMLNode, container: String) {
		var inlineRun = [HTMLNode]()

		for child in node.children {
			if child.isText || (child.isElement && HTMLElements.inline.contains(child.name) && !Self.containsBlock(child)) {
				inlineRun.append(child)
				continue
			}

			guard child.isElement else {
				continue
			}

			appendBlock(nodes: inlineRun, tag: ContentBlock.looseTextTag, container: container)
			inlineRun.removeAll()

			if HTMLElements.atomicBlocks.contains(child.name) {
				appendBlock(nodes: [child], tag: child.name, container: container)
			} else {
				let description = Self.describe(child)
				visitChildren(of: child, container: description.isEmpty ? container : description)
			}
		}

		appendBlock(nodes: inlineRun, tag: ContentBlock.looseTextTag, container: container)
	}

	private mutating func appendBlock(nodes: [HTMLNode], tag: String, container: String) {
		guard !nodes.isEmpty else {
			return
		}

		var text = ""
		var linkText = 0
		var mediaNodes = [HTMLNode]()

		for node in nodes {
			text += node.textContent
			if HTMLElements.media.contains(node.name) {
				mediaNodes.append(node)
			}
			node.forEachDescendant { descendant in
				if HTMLElements.media.contains(descendant.name) {
					mediaNodes.append(descendant)
				}
			}
			let links = node.name == "a" ? [node] : node.descendants(named: "a")
			linkText += links.reduce(0) { $0 + $1.textContent.collapsingWhitespace.count }
		}

		text = text.collapsingWhitespace
		let hasMedia = !mediaNodes.isEmpty
		guard !text.isEmpty || hasMedia else {
			return
		}

		// A lone image directly inside a container is best described as an image.
		var tag = tag
		if text.isEmpty, nodes.count == 1, let node = nodes.first, HTMLElements.media.contains(node.name) {
			tag = node.name
		}

		let altText = mediaNodes.lazy
			.compactMap { $0.attribute("alt")?.collapsingWhitespace }
			.first { !$0.isEmpty }

		// Images that link to other pages, such as story cards, count as links even though they have no text.
		let linkDensity = if text.isEmpty {
			hasMedia && mediaNodes.allSatisfy(Self.linksToAnotherPage) ? 1.0 : 0
		} else {
			min(1, Double(linkText) / Double(text.count))
		}

		blocks.append(ContentBlock(
			number: blocks.count + 1,
			tag: tag,
			nodes: nodes,
			container: container,
			text: text,
			linkDensity: linkDensity,
			mediaDescription: altText,
			hasMedia: hasMedia
		))
	}

	/// Whether an inline element, such as a link wrapping a card, contains block content.
	private static func containsBlock(_ node: HTMLNode) -> Bool {
		node.firstDescendant { $0.isElement && !HTMLElements.inline.contains($0.name) } != nil
	}

	/// Whether a media element is wrapped in a link to another page. Links to an image file,
	/// usually a larger copy of the same picture, don't count.
	private static func linksToAnotherPage(_ media: HTMLNode) -> Bool {
		guard let href = media.ancestors.first(where: { $0.name == "a" })?.attribute("href"),
			  !href.isEmpty, !href.hasPrefix("#") else {
			return false
		}
		let pathExtension = URL(string: href)?.pathExtension.lowercased() ?? ""
		return !imageFileExtensions.contains(pathExtension)
	}

	private static let imageFileExtensions: Set<String> = ["avif", "gif", "heic", "jpeg", "jpg", "png", "svg", "webp"]

	/// A compact CSS-like description of an element, such as `div#main.post-body`,
	/// or an empty string for an element with no identifying attributes.
	private static func describe(_ node: HTMLNode) -> String {
		var description = ""
		if let id = node.attribute("id")?.split(separator: " ").first {
			description += "#\(id)"
		}
		let classes = node.attribute("class")?.split(separator: " ").prefix(2) ?? []
		for className in classes {
			description += ".\(className)"
		}
		let isLandmark = ["article", "main", "section", "header", "footer", "figcaption"].contains(node.name)
		guard !description.isEmpty || isLandmark else {
			return ""
		}
		return String((node.name + description).prefix(48))
	}

}
