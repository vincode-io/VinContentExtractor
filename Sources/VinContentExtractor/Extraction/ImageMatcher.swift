//
//  ImageMatcher.swift
//  VinContentExtractor
//

import Foundation

/// Decides whether an image in a block is the same picture as a page's lead image.
///
/// The lead image URL from `og:image` usually differs from the `<img>` source: it may be
/// served from a CDN, carry resizing query parameters, or point at a different size of
/// the same upload (WordPress names these like `photo-1024x768.jpg`, other sites like
/// `l-photo.jpg`). So images are compared by file name, with size suffixes and labels removed.
enum ImageMatcher {

	/// The shortest file name, without its extension, that's matched despite an added size label,
	/// so short generic names like `1.jpg` and `image-1.jpg` aren't taken for the same picture.
	private static let minimumLabeledStemLength = 8
	/// The longest size label, such as `l`, `sm`, `large`, or `original`, ignored when matching file names.
	private static let maximumSizeLabelLength = 8
	private static let labelSeparators: Set<Character> = ["-", "_", "."]

	/// Whether any image in `block` matches `imageURL`.
	static func block(_ block: ContentBlock, contains imageURL: String) -> Bool {
		guard let key = fileKey(for: imageURL) else {
			return false
		}
		return imageSources(in: block).contains { source in
			fileKey(for: source).map { isSameImage(key, $0) } ?? false
		}
	}

	/// Whether two file keys name the same picture. Besides an exact match, a short size label
	/// that one name adds before or after the other, like `l-photo-1234.jpg` for `photo-1234.jpg`,
	/// is ignored.
	static func isSameImage(_ key: String, _ otherKey: String) -> Bool {
		guard key != otherKey else {
			return true
		}

		let (shorter, longer) = key.count < otherKey.count ? (key, otherKey) : (otherKey, key)
		guard let (shortStem, shortExtension) = splitExtension(of: shorter),
			  let (longStem, longExtension) = splitExtension(of: longer),
			  shortExtension == longExtension,
			  shortStem.count >= minimumLabeledStemLength,
			  (1...maximumSizeLabelLength).contains(longStem.count - shortStem.count - 1) else {
			return false
		}

		let isPrefixed = longStem.hasSuffix(shortStem) && longStem.dropLast(shortStem.count).last.map(labelSeparators.contains) == true
		let isSuffixed = longStem.hasPrefix(shortStem) && longStem.dropFirst(shortStem.count).first.map(labelSeparators.contains) == true
		return isPrefixed || isSuffixed
	}

	private static func splitExtension(of fileName: String) -> (stem: Substring, pathExtension: Substring)? {
		guard let dot = fileName.lastIndex(of: ".") else {
			return nil
		}
		return (fileName[..<dot], fileName[fileName.index(after: dot)...])
	}

	/// Every image URL referenced by the block, including `srcset` candidates and lazy loading attributes.
	static func imageSources(in block: ContentBlock) -> [String] {
		var sources = [String]()
		for node in block.nodes {
			sources += imageSources(of: node)
			node.forEachDescendant { sources += imageSources(of: $0) }
		}
		return sources
	}

	/// The image URLs an `img` or `source` element references, or none for any other element.
	static func imageSources(of node: HTMLNode) -> [String] {
		guard node.name == "img" || node.name == "source" else {
			return []
		}

		var sources = [String]()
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
		return sources
	}

	/// Keys naming the pictures an `img` element shows, so a second copy of the same picture can be
	/// recognized. Pages often include the same picture twice, cropped or sized differently, and show
	/// only one with CSS depending on the screen size. Unlike `fileKey(for:)`, each key keeps the
	/// file's directory, so unrelated images with a generic name like `image.jpg` don't match.
	static func pictureKeys(of image: HTMLNode) -> Set<String> {
		Set(imageSources(of: image).compactMap { source in
			guard let fileKey = fileKey(for: source) else {
				return nil
			}
			let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
			let path = URL(string: trimmed)?.path() ?? String(trimmed.split(separator: "?").first ?? "")
			let directory = path.split(separator: "/").dropLast().joined(separator: "/").lowercased()
			return "\(directory)/\(fileKey)"
		})
	}

	/// The lowercased file name of an image URL without its extension's size suffix,
	/// such as `photo.jpg` for `https://cdn.example.com/2026/photo-1024x768.jpg?w=640`.
	/// Custom crops that WordPress plugins add a timestamp to after the size, like
	/// `photo-1152x648-1796248048.jpg`, have the timestamp removed too.
	static func fileKey(for urlString: String) -> String? {
		let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.hasPrefix("data:") else {
			return nil
		}

		let path = URL(string: trimmed)?.path() ?? String(trimmed.split(separator: "?").first ?? "")
		guard let fileName = path.split(separator: "/").last?.lowercased(), fileName.contains(".") else {
			return nil
		}
		return fileName.replacing(/-\d+x\d+(?:-\d+)?(?=\.[a-z0-9]+$)/, with: "")
	}

}
