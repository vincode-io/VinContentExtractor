//
//  ContentExtractorTests.swift
//  VinContentExtractorTests
//

import Foundation
import Testing
@testable import VinContentExtractor

/// End-to-end tests that run the on-device language model. They're skipped on
/// machines where Apple Intelligence isn't available.
@Suite(.enabled(if: ContentExtractor.isAvailable, "Requires Apple Intelligence"))
struct ContentExtractorTests {

	private static let articleHTML = """
		<!DOCTYPE html>
		<html lang="en">
		<head>
		<title>Growing Tomatoes on a Balcony | Garden Weekly</title>
		<meta name="author" content="Sam Rivera">
		</head>
		<body>
		<div class="site-header"><a href="/">Garden Weekly</a> <a href="/subscribe">Subscribe</a></div>
		<ul class="menu"><li><a href="/news">News</a></li><li><a href="/how-to">How To</a></li><li><a href="/shop">Shop</a></li></ul>
		<div class="content">
		<h1>Growing Tomatoes on a Balcony</h1>
		<p>Tomatoes are one of the most rewarding plants to grow in a small space. With a sunny balcony, \
		a large pot, and a little attention, you can harvest fresh fruit all summer long.</p>
		<p>Choose a compact variety such as a cherry or patio tomato. These stay small enough for a \
		container and produce fruit earlier than the large beefsteak varieties grown in gardens.</p>
		<h2>Watering</h2>
		<p>Containers dry out quickly, so check the soil every morning. Water deeply whenever the top \
		few centimeters feel dry, and avoid splashing the leaves to keep disease away.</p>
		<p>A layer of mulch on top of the soil slows evaporation and keeps the roots at an even \
		temperature during hot afternoons.</p>
		</div>
		<div class="newsletter"><p>Sign up for our newsletter to get gardening tips every week!</p></div>
		<div class="related"><p><a href="/a">10 herbs for your kitchen</a></p><p><a href="/b">Best pots of the year</a></p></div>
		<div class="footer"><p>© 2026 Garden Weekly. All rights reserved. <a href="/privacy">Privacy</a></p></div>
		</body>
		</html>
		"""

	@Test func extractsArticle() async throws {
		let extractor = ContentExtractor()
		let content = try #require(try await extractor.extract(html: Self.articleHTML, url: URL(string: "https://example.com/tomatoes")))

		#expect(content.title == "Growing Tomatoes on a Balcony")
		#expect(content.byline == "Sam Rivera")
		#expect(content.language == "en")
		#expect(content.textContent.contains("Containers dry out quickly"))
		#expect(content.textContent.contains("compact variety"))
		#expect(!content.textContent.contains("newsletter"))
		#expect(!content.textContent.contains("All rights reserved"))
		#expect(!content.content.contains("<h1>"))
	}

	@Test func returnsNilForEmptyPage() async throws {
		let extractor = ContentExtractor()
		let content = try await extractor.extract(html: "<html><head></head><body></body></html>")

		#expect(content == nil)
	}

}
