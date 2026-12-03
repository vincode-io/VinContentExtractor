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

	@Test func dropsRepeatedSizesOfAnImage() {
		// Ars Technica shows one of two sizes of the hero image depending on the screen width.
		let html = assemble(#"""
		<figure><a href="/uploads/bird.jpg">\#
		<img class="hidden" src="/uploads/bird-640x427.jpg" srcset="/uploads/bird-640x427.jpg 640w, /uploads/bird-1024x683.jpg 1024w">\#
		<img class="intro-image" src="/uploads/bird-1152x648-1796248048.jpg" srcset="/uploads/bird-1152x648-1796248048.jpg 1152w, /uploads/bird-384x216-1796248047.jpg 384w">\#
		</a></figure>
		"""#)

		#expect(html.contains("bird-640x427.jpg"))
		#expect(!html.contains("bird-1152x648"))
	}

	@Test func dropsRepeatedCropsOfAnImage() {
		// The Verge shows one of two crops of the hero image depending on the screen width.
		let html = assemble(#"""
		<div class="entry-image">\#
		<div class="mobile"><img src="https://cdn.example.com/2026/03/Lamp.jpg?crop=0,0,100,100&amp;w=2400"></div>\#
		<div class="desktop"><img src="https://cdn.example.com/2026/03/Lamp.jpg?crop=0,10,100,78&amp;w=2400"></div>\#
		</div>
		"""#)

		#expect(html.components(separatedBy: "<img").count == 2)
		#expect(html.contains("crop=0,0,100,100"))
	}

	@Test func dropsRepeatedPictureElements() {
		let html = assemble(#"""
		<p><picture><source srcset="/a/photo.webp"><img src="/a/photo.jpg"></picture></p>\#
		<p><picture><source srcset="/a/photo-800x600.webp"><img src="/a/photo-800x600.jpg"></picture></p>
		"""#)

		#expect(html.components(separatedBy: "<picture").count == 2)
		#expect(!html.contains("800x600"))
	}

	@Test func keepsDifferentImagesWithTheSameName() {
		let html = assemble(#"<p><img src="/posts/1/image.jpg"></p><p><img src="/posts/2/image.jpg"></p>"#)

		#expect(html.contains("/posts/1/image.jpg"))
		#expect(html.contains("/posts/2/image.jpg"))
	}

	@Test func preservesEncodedText() {
		let html = assemble("<p>Fish &amp; chips &lt;3</p>")

		#expect(html == "<p>Fish &amp; chips &lt;3</p>\n")
	}

}
