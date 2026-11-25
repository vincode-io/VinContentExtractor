//
//  LinkedDataArticle.swift
//  VinContentExtractor
//

import Foundation

/// Article metadata from a page's schema.org JSON-LD, such as
/// `<script type="application/ld+json">{"@type": "NewsArticle", ...}</script>`.
struct LinkedDataArticle {

	private static let articleTypes: Set<String> = [
		"Article", "NewsArticle", "BlogPosting", "Report", "ScholarlyArticle", "TechArticle",
		"AnalysisNewsArticle", "OpinionNewsArticle", "ReviewNewsArticle", "ReportageNewsArticle",
		"SocialMediaPosting", "LiveBlogPosting", "WebPage"
	]

	let headline: String?
	let author: String?
	let description: String?
	let datePublished: String?
	let publisher: String?
	let image: String?

	/// Finds the first article object in the document's JSON-LD, or returns `nil` if there isn't one.
	init?(document: HTMLNode) {
		let scripts = document.descendants(named: "script").filter {
			$0.attribute("type")?.lowercased() == "application/ld+json"
		}

		// Script contents are raw text, so they aren't entity decoded.
		let article = scripts.lazy
			.map { Data($0.children.map(\.rawText).joined().utf8) }
			.compactMap { try? JSONSerialization.jsonObject(with: $0) }
			.compactMap { Self.findArticle(in: $0) }
			.first

		guard let article else {
			return nil
		}

		headline = Self.string(article["headline"]) ?? Self.string(article["name"])
		author = Self.names(article["author"]) ?? Self.names(article["creator"])
		description = Self.string(article["description"])
		datePublished = Self.string(article["datePublished"]) ?? Self.string(article["dateCreated"])
		publisher = Self.names(article["publisher"])
		image = Self.url(article["image"]) ?? Self.string(article["thumbnailUrl"])
	}

}

// MARK: - Helpers

private extension LinkedDataArticle {

	/// Searches the JSON-LD for an article object, looking inside arrays and `@graph`.
	/// A specific article type is preferred over a generic `WebPage`.
	static func findArticle(in object: Any) -> [String: Any]? {
		var candidates = [[String: Any]]()
		collectTypedObjects(in: object, into: &candidates)

		let articles = candidates.filter { !types(of: $0).isDisjoint(with: articleTypes) }
		return articles.first { !types(of: $0).contains("WebPage") } ?? articles.first
	}

	static func collectTypedObjects(in object: Any, into candidates: inout [[String: Any]]) {
		if let array = object as? [Any] {
			for element in array {
				collectTypedObjects(in: element, into: &candidates)
			}
		} else if let dictionary = object as? [String: Any] {
			if dictionary["@type"] != nil {
				candidates.append(dictionary)
			}
			if let graph = dictionary["@graph"] {
				collectTypedObjects(in: graph, into: &candidates)
			}
		}
	}

	static func types(of object: [String: Any]) -> Set<String> {
		if let type = object["@type"] as? String {
			return [type]
		}
		return Set(object["@type"] as? [String] ?? [])
	}

	static func string(_ value: Any?) -> String? {
		guard let string = value as? String else {
			return nil
		}
		let decoded = HTMLEntities.decode(string).collapsingWhitespace
		return decoded.isEmpty ? nil : decoded
	}

	/// Reads an image value, which may be a URL string, an `ImageObject` with a `url`, or an
	/// array of either. Objects that only reference another node by `@id` are ignored.
	static func url(_ value: Any?) -> String? {
		if let array = value as? [Any] {
			return array.lazy.compactMap { url($0) }.first
		}
		if let dictionary = value as? [String: Any] {
			return string(dictionary["url"]) ?? string(dictionary["contentUrl"])
		}
		return string(value)
	}

	/// Reads a person or organization value, which may be a string, an object with a
	/// `name`, or an array of either.
	static func names(_ value: Any?) -> String? {
		if let array = value as? [Any] {
			let names = array.compactMap { names($0) }
			return names.isEmpty ? nil : names.formatted(.list(type: .and))
		}
		if let dictionary = value as? [String: Any] {
			return string(dictionary["name"])
		}
		return string(value)
	}

}
