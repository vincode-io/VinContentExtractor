//
//  ContentAssembler.swift
//  VinContentExtractor
//

import Foundation

/// Writes the selected blocks back out as clean HTML.
///
/// Presentational attributes such as `class`, `style`, and `data-*` are dropped,
/// lazily loaded images are given their real source, and relative URLs are made
/// absolute so the content renders correctly outside the original page.
struct ContentAssembler {

	private static let allowedAttributes: Set<String> = [
		"alt", "cite", "colspan", "controls", "datetime", "dir", "headers", "height", "href", "lang",
		"media", "poster", "reversed", "rowspan", "scope", "sizes", "src", "srcset", "start", "title",
		"type", "width"
	]

	private static let urlAttributes: Set<String> = ["cite", "href", "poster", "src"]

	/// Attributes lazy loading scripts use to hold the real image source, and the attribute each belongs in.
	private static let lazyLoadAttributes: [(source: String, target: String)] = [
		("data-src", "src"), ("data-lazy-src", "src"), ("data-original", "src"), ("data-url", "src"),
		("data-srcset", "srcset"), ("data-lazy-srcset", "srcset")
	]

	let baseURL: URL?

	init(pageURL: URL?, baseHref: String?) {
		if let baseHref, let base = URL(string: baseHref, relativeTo: pageURL) {
			baseURL = base.absoluteURL
		} else {
			baseURL = pageURL
		}
	}

	func html(for blocks: [ContentBlock]) -> String {
		var html = ""
		var writtenPictures = Set<String>()
		for block in blocks {
			// Loose text has no element of its own, so give it a paragraph.
			let isLooseText = block.tag == ContentBlock.looseTextTag
			if isLooseText {
				html += "<p>"
			}
			for node in block.nodes {
				serialize(node, into: &html, writtenPictures: &writtenPictures)
			}
			if isLooseText {
				html += "</p>"
			}
			html += "\n"
		}
		return html
	}

	/// Writes out a node and its children. Images showing a picture that's already been written are
	/// left out, since pages often include a second copy of a picture, such as a differently cropped
	/// one for wider screens, and rely on CSS to show only one of them.
	private func serialize(_ node: HTMLNode, into html: inout String, writtenPictures: inout Set<String>) {
		switch node.kind {
		case .text:
			html += node.rawText
		case .document:
			for child in node.children {
				serialize(child, into: &html, writtenPictures: &writtenPictures)
			}
		case .element:
			if node.name == "img" {
				let pictures = ImageMatcher.pictureKeys(of: node)
				guard pictures.isDisjoint(with: writtenPictures) else {
					return
				}
				writtenPictures.formUnion(pictures)
			} else if node.name == "picture" {
				// Leave out the whole element, with its `source` alternatives, when its image is a repeat.
				// Its image records itself as written when it's serialized below.
				let pictures = node.descendants(named: "img").reduce(into: Set<String>()) { $0.formUnion(ImageMatcher.pictureKeys(of: $1)) }
				guard pictures.isDisjoint(with: writtenPictures) else {
					return
				}
			}

			html += "<\(node.name)"
			for attribute in cleanedAttributes(of: node) {
				html += " \(attribute.name)=\"\(HTMLEntities.encodeAttribute(attribute.value))\""
			}
			html += ">"

			guard !HTMLElements.void.contains(node.name) else {
				return
			}
			for child in node.children {
				serialize(child, into: &html, writtenPictures: &writtenPictures)
			}
			html += "</\(node.name)>"
		}
	}

	private func cleanedAttributes(of node: HTMLNode) -> [HTMLAttribute] {
		var attributes = node.attributes

		if node.name == "img" || node.name == "source" {
			for (source, target) in Self.lazyLoadAttributes {
				guard let lazyValue = node.attribute(source), !lazyValue.isEmpty else {
					continue
				}
				let current = attributes.first { $0.name == target }?.value ?? ""
				if current.isEmpty || current.hasPrefix("data:") {
					attributes.removeAll { $0.name == target }
					attributes.append(HTMLAttribute(name: target, value: lazyValue))
				}
			}
		}

		return attributes.compactMap { attribute in
			guard Self.allowedAttributes.contains(attribute.name) else {
				return nil
			}

			var attribute = attribute
			if Self.urlAttributes.contains(attribute.name) {
				let value = attribute.value.trimmingCharacters(in: .whitespacesAndNewlines)
				if value.lowercased().hasPrefix("javascript:") {
					return nil
				}
				attribute.value = resolve(value)
			} else if attribute.name == "srcset" {
				attribute.value = resolveSourceSet(attribute.value)
			}
			return attribute
		}
	}

	/// Makes a URL absolute against the page. Fragment-only links are left alone.
	private func resolve(_ value: String) -> String {
		guard let baseURL, !value.isEmpty, !value.hasPrefix("#"), !value.hasPrefix("data:"),
			  let url = URL(string: value, relativeTo: baseURL) else {
			return value
		}
		return url.absoluteString
	}

	/// Resolves each candidate in a `srcset`, such as `a.jpg 1x, b.jpg 2x`.
	private func resolveSourceSet(_ value: String) -> String {
		value
			.split(separator: ",")
			.map { candidate in
				var parts = candidate.split(whereSeparator: \.isWhitespace).map(String.init)
				if let url = parts.first {
					parts[0] = resolve(url)
				}
				return parts.joined(separator: " ")
			}
			.joined(separator: ", ")
	}

}
