//
//  ContentAssemblerTests.swift
//  VinContentExtractorTests
//

import Foundation
import Testing
@testable import VinContentExtractor

struct ContentAssemblerTests {

	private let pageURL = URL(string: "https://example.com/posts/article.html")

	private func assemble(_ html: String, baseHref: String? = nil) -> String {
		let blocks = BlockSegmenter.segment(DocumentCleaner.clean(HTMLParser.parse(html)))
		return ContentAssembler(pageURL: pageURL, baseHref: baseHref).html(for: blocks)
	}

	@Test func stripsPresentationalAttributes() {
		let html = assemble(#"<p class="lead" style="color: red" data-x="1" id="p1">Text</p>"#)

		#expect(html == "<p>Text</p>\n")
	}

	@Test func resolvesRelativeURLs() {
		let html = assemble(##"<p><a href="../about">About</a> <a href="#note">Note</a> <img src="/img/a.jpg" srcset="a.jpg 1x, /b.jpg 2x"></p>"##)

		#expect(html.contains(#"href="https://example.com/about""#))
		#expect(html.contains(##"href="#note""##))
		#expect(html.contains(#"src="https://example.com/img/a.jpg""#))
		#expect(html.contains(#"srcset="https://example.com/posts/a.jpg 1x, https://example.com/b.jpg 2x""#))
	}

	@Test func resolvesAgainstBaseElement() {
		let html = assemble(#"<p><img src="a.jpg"></p>"#, baseHref: "https://cdn.example.com/media/")

		#expect(html.contains(#"src="https://cdn.example.com/media/a.jpg""#))
	}

	@Test func promotesLazyLoadedImageSources() {
		let html = assemble(#"<p><img src="data:image/gif;base64,R0lGOD" data-src="/real.jpg" alt="Real"></p>"#)

		#expect(html.contains(#"src="https://example.com/real.jpg""#))
		#expect(html.contains(#"alt="Real""#))
		#expect(!html.contains("data:image"))
	}

	@Test func dropsJavaScriptLinks() {
		let html = assemble(#"<p><a href="javascript:void(0)">Click</a></p>"#)

		#expect(html == "<p><a>Click</a></p>\n")
	}

	@Test func wrapsLooseTextInParagraphs() {
		let html = assemble("<div>Loose <b>text</b></div>")

		#expect(html == "<p>Loose <b>text</b></p>\n")
	}

	@Test func preservesEncodedText() {
		let html = assemble("<p>Fish &amp; chips &lt;3</p>")

		#expect(html == "<p>Fish &amp; chips &lt;3</p>\n")
	}

}
