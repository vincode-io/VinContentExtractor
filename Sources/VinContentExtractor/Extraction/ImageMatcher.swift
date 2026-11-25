//
//  ImageMatcher.swift
//  VinContentExtractor
//

import Foundation

/// Decides whether an image in a block is the same picture as a page's lead image.
///
/// The lead image URL from `og:image` usually differs from the `<img>` source: it may be
/// served from a CDN, carry resizing query parameters, or point at a different size of
/// the same upload (WordPress names these like `photo-1024x768.jpg`). So images are
/// compared by file name, with size suffixes removed.
enum ImageMatcher {

	/// Whether any image in `block` matches `imageURL`.
	static func block(_ block: ContentBlock, contains imageURL: String) -> Bool {
		guard let key = fileKey(for: imageURL) else {
			return false
		}
		return imageSources(in: block).contains { fileKey(for: $0) == key }
	}

	/// Every image URL referenced by the block, including `srcset` candidates and lazy loading attributes.
	static func imageSources(in block: ContentBlock) -> [String] {
		var sources = [String]()

		func collect(from node: HTMLNode) {
			guard node.name == "img" || node.name == "source" else {
				return
			}
			for name in ["src", "data-src", "data-lazy-src", "data-original"] {
				if let value = node.attribute(name) {
					sources.append(value)
				}
			}
			for name in ["srcset", "data-srcset", "data-lazy-srcset"] {
				for candidate in node.attribute(name)?.split(separator: ",") ?? [] {
					if let url = candidate.split(whereSeparator: \.isWhitespace).first {
						sources.append(String(url))
					}
				}
			}
		}

		for node in block.nodes {
			collect(from: node)
			node.forEachDescendant(collect)
		}
		return sources
	}

	/// The lowercased file name of an image URL without its extension's size suffix,
	/// such as `photo.jpg` for `https://cdn.example.com/2026/photo-1024x768.jpg?w=640`.
	static func fileKey(for urlString: String) -> String? {
		let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.hasPrefix("data:") else {
			return nil
		}

		let path = URL(string: trimmed)?.path() ?? String(trimmed.split(separator: "?").first ?? "")
		guard let fileName = path.split(separator: "/").last?.lowercased(), fileName.contains(".") else {
			return nil
		}
		return fileName.replacing(/-\d+x\d+(?=\.[a-z0-9]+$)/, with: "")
	}

}
