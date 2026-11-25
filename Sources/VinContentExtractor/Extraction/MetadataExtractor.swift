//
//  MetadataExtractor.swift
//  VinContentExtractor
//

import Foundation

/// Reads article metadata from `<meta>` tags, JSON-LD, and well known elements.
///
/// This must run before `DocumentCleaner`, which removes the `<script>` elements
/// that hold JSON-LD.
enum MetadataExtractor {

	static func extract(from document: HTMLNode) -> PageMetadata {
		let meta = metaValues(in: document)
		let linkedData = LinkedDataArticle(document: document)
		let html = document.firstDescendant { $0.name == "html" }

		var metadata = PageMetadata()

		metadata.title = firstNonEmpty(
			meta["og:title"],
			meta["twitter:title"],
			linkedData?.headline,
			meta["dc.title"],
			document.firstDescendant { $0.name == "title" }.map { cleanedTitle($0.textContent) },
			document.firstDescendant { $0.name == "h1" }?.textContent
		)

		metadata.byline = firstNonEmpty(
			linkedData?.author,
			meta["author"],
			meta["dc.creator"],
			meta["parsely-author"],
			meta["article:author"].flatMap { $0.contains("://") ? nil : $0 },
			bylineElementText(in: document)
		)

		metadata.excerpt = firstNonEmpty(
			meta["og:description"],
			meta["description"],
			meta["twitter:description"],
			linkedData?.description
		)

		metadata.siteName = firstNonEmpty(
			meta["og:site_name"],
			linkedData?.publisher,
			meta["application-name"]
		)

		metadata.imageURL = firstNonEmpty(
			meta["og:image"],
			meta["og:image:url"],
			meta["twitter:image"],
			linkedData?.image
		)

		metadata.publishedDate = [
			linkedData?.datePublished,
			meta["article:published_time"],
			meta["datepublished"],
			meta["parsely-pub-date"],
			meta["dc.date"],
			meta["date"],
			document.firstDescendant { $0.name == "time" }?.attribute("datetime")
		]
			.lazy
			.compactMap { $0.flatMap(parseDate) }
			.first

		metadata.language = firstNonEmpty(html?.attribute("lang"), meta["og:locale"]?.replacing("_", with: "-"))
		metadata.direction = firstNonEmpty(html?.attribute("dir"))?.lowercased()
		metadata.baseHref = firstNonEmpty(document.firstDescendant { $0.name == "base" }?.attribute("href"))

		return metadata
	}

	/// Parses the common ISO 8601 forms found in article metadata.
	static func parseDate(_ string: String) -> Date? {
		let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
		if let date = try? Date(trimmed, strategy: .iso8601) {
			return date
		}
		if let date = try? Date(trimmed, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
			return date
		}
		if let date = try? Date(trimmed, strategy: Date.ISO8601FormatStyle().year().month().day()) {
			return date
		}
		return nil
	}

}

// MARK: - Helpers

private extension MetadataExtractor {

	/// Collects `<meta>` content keyed by lowercased `property`, `name`, or `itemprop`.
	/// The first value for a key wins.
	static func metaValues(in document: HTMLNode) -> [String: String] {
		var values = [String: String]()
		for meta in document.descendants(named: "meta") {
			guard let content = meta.attribute("content")?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty else {
				continue
			}
			for keyAttribute in ["property", "name", "itemprop"] {
				// A property attribute may hold several space separated names.
				for key in meta.attribute(keyAttribute)?.lowercased().split(separator: " ") ?? [] where values[String(key)] == nil {
					values[String(key)] = content
				}
			}
		}
		return values
	}

	/// Removes the site name from a `<title>`, such as "Article Title | Site Name".
	static func cleanedTitle(_ title: String) -> String {
		let title = title.collapsingWhitespace
		for separator in [" | ", " - ", " – ", " — ", " · ", " :: ", " / "] {
			guard let range = title.range(of: separator, options: .backwards) else {
				continue
			}
			let candidate = String(title[..<range.lowerBound])
			// Only trust the split if it leaves a reasonable title behind.
			if candidate.split(separator: " ").count >= 3 {
				return candidate
			}
		}
		return title
	}

	static func bylineElementText(in document: HTMLNode) -> String? {
		let element = document.firstDescendant { node in
			guard node.isElement else {
				return false
			}
			if node.attribute("rel") == "author" || node.attribute("itemprop")?.contains("author") == true {
				return true
			}
			let classAndID = node.classAndID
			return classAndID.contains("byline") || classAndID.split(separator: " ").contains("author")
		}

		guard let text = element?.textContent.collapsingWhitespace, !text.isEmpty, text.count < 100 else {
			return nil
		}
		return text
	}

	static func firstNonEmpty(_ values: String?...) -> String? {
		values
			.lazy
			.compactMap { $0?.collapsingWhitespace }
			.first { !$0.isEmpty }
	}

}
