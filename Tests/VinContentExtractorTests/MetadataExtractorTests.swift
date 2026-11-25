//
//  MetadataExtractorTests.swift
//  VinContentExtractorTests
//

import Foundation
import Testing
@testable import VinContentExtractor

struct MetadataExtractorTests {

	@Test func readsOpenGraphAndMetaTags() {
		let html = """
			<html lang="en-US" dir="LTR"><head>
			<title>Ignored | Example</title>
			<meta property="og:title" content="The Real Title">
			<meta property="og:site_name" content="Example News">
			<meta property="og:image" content="https://example.com/hero.jpg">
			<meta name="description" content="A short summary.">
			<meta name="author" content="Jane Doe">
			<meta property="article:published_time" content="2026-03-04T05:06:07Z">
			<base href="https://cdn.example.com/">
			</head><body></body></html>
			"""
		let metadata = MetadataExtractor.extract(from: HTMLParser.parse(html))

		#expect(metadata.title == "The Real Title")
		#expect(metadata.siteName == "Example News")
		#expect(metadata.excerpt == "A short summary.")
		#expect(metadata.byline == "Jane Doe")
		#expect(metadata.language == "en-US")
		#expect(metadata.direction == "ltr")
		#expect(metadata.baseHref == "https://cdn.example.com/")
		#expect(metadata.imageURL == "https://example.com/hero.jpg")
		#expect(metadata.publishedDate == Date(timeIntervalSince1970: 1_772_600_767))
	}

	@Test func prefersJSONLinkedDataForAuthorAndDate() {
		let html = """
			<head><script type="application/ld+json">
			{"@context": "https://schema.org", "@graph": [
				{"@type": "WebSite", "name": "Site"},
				{"@type": "NewsArticle", "headline": "Linked Headline",
				 "author": [{"@type": "Person", "name": "Ann"}, {"@type": "Person", "name": "Bo"}],
				 "datePublished": "2026-01-02T03:04:05.678Z",
				 "image": [{"@type": "ImageObject", "url": "https://example.com/linked.jpg"}],
				 "publisher": {"@type": "Organization", "name": "The Paper"}}
			]}
			</script><meta name="author" content="Meta Author"></head>
			"""
		let metadata = MetadataExtractor.extract(from: HTMLParser.parse(html))

		#expect(metadata.title == "Linked Headline")
		#expect(metadata.byline == "Ann and Bo")
		#expect(metadata.siteName == "The Paper")
		#expect(metadata.imageURL == "https://example.com/linked.jpg")
		#expect(metadata.publishedDate != nil)
	}

	@Test func removesSiteNameFromTitleElement() {
		let html = "<title>How to Build a Better Parser | Example Blog</title>"
		let metadata = MetadataExtractor.extract(from: HTMLParser.parse(html))

		#expect(metadata.title == "How to Build a Better Parser")
	}

	@Test func keepsShortTitlesWhole() {
		let html = "<title>Swift - Apple</title>"
		let metadata = MetadataExtractor.extract(from: HTMLParser.parse(html))

		#expect(metadata.title == "Swift - Apple")
	}

	@Test(arguments: ["2026-03-04T05:06:07Z", "2026-03-04T05:06:07.123Z", "2026-03-04T05:06:07+02:00", "2026-03-04"])
	func parsesDateFormats(_ string: String) {
		#expect(MetadataExtractor.parseDate(string) != nil)
	}

}
