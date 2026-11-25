//
//  HTMLEntitiesTests.swift
//  VinContentExtractorTests
//

import Testing
@testable import VinContentExtractor

struct HTMLEntitiesTests {

	@Test(arguments: [
		("Tom &amp; Jerry", "Tom & Jerry"),
		("&lt;tag&gt;", "<tag>"),
		("&#8217;", "’"),
		("&#x2014;", "—"),
		("caf&eacute;", "café"),
		("&nbsp", "\u{00A0}"),
		("AT&T", "AT&T"),
		("&unknown;", "&unknown;"),
		("no entities", "no entities"),
	])
	func decodes(input: String, expected: String) {
		#expect(HTMLEntities.decode(input) == expected)
	}

	@Test func encodesAttributeValues() {
		#expect(HTMLEntities.encodeAttribute(#"a "b" & <c>"#) == "a &quot;b&quot; &amp; &lt;c&gt;")
	}

}
