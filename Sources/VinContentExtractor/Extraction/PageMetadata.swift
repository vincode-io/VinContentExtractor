//
//  PageMetadata.swift
//  VinContentExtractor
//

import Foundation

/// Article metadata gathered from a page's markup, independent of its main content.
struct PageMetadata: Equatable {
	var title: String?
	var byline: String?
	var excerpt: String?
	var siteName: String?
	/// The article's lead image, such as from `og:image`.
	var imageURL: String?
	var language: String?
	var direction: String?
	var publishedDate: Date?
	/// The `href` of the page's `<base>` element, if any.
	var baseHref: String?
}
