//
//  ExtractedContent.swift
//  VinContentExtractor
//

import Foundation

/// The main content and metadata extracted from a web page.
public struct ExtractedContent: Codable, Sendable, Equatable {
	/// The article title.
	public let title: String?
	/// The cleaned HTML of the main content.
	public let content: String
	/// The plain text of the main content.
	public let textContent: String
	/// A short description of the article.
	public let excerpt: String?
	/// The article's author.
	public let byline: String?
	/// The text direction of the page, such as `ltr` or `rtl`.
	public let direction: String?
	/// The name of the site that published the article.
	public let siteName: String?
	/// The language of the page, such as `en-US`.
	public let language: String?
	/// The date the article was published.
	public let publishedDate: Date?

	/// The number of characters in `textContent`.
	public var length: Int {
		textContent.count
	}

	public init(title: String?,
				content: String,
				textContent: String,
				excerpt: String?,
				byline: String?,
				direction: String?,
				siteName: String?,
				language: String?,
				publishedDate: Date?) {
		self.title = title
		self.content = content
		self.textContent = textContent
		self.excerpt = excerpt
		self.byline = byline
		self.direction = direction
		self.siteName = siteName
		self.language = language
		self.publishedDate = publishedDate
	}
}
