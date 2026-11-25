//
//  HTMLElements.swift
//  VinContentExtractor
//

import Foundation

/// Groups of HTML element names used while parsing and extracting content.
enum HTMLElements {

	/// Elements that never have content or an end tag.
	static let void: Set<String> = [
		"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"
	]

	static let headings: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]

	/// Start tags that implicitly close an open `<p>`.
	static let closesParagraph: Set<String> = [
		"address", "article", "aside", "blockquote", "details", "dialog", "div", "dl", "fieldset",
		"figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "header",
		"hgroup", "hr", "li", "main", "menu", "nav", "ol", "p", "pre", "section", "table", "ul"
	]

	/// Elements that stop the search for an element to implicitly close.
	static let scopeBoundaries: Set<String> = [
		"applet", "button", "caption", "html", "marquee", "object", "table", "td", "template", "th"
	]

	/// Elements that are rendered inline and can be grouped with surrounding text.
	static let inline: Set<String> = [
		"a", "abbr", "acronym", "b", "bdi", "bdo", "big", "br", "cite", "code", "data", "del", "dfn",
		"em", "font", "i", "img", "ins", "kbd", "mark", "q", "s", "samp", "small", "span", "strike",
		"strong", "sub", "sup", "time", "tt", "u", "var", "wbr"
	]

	/// Elements that are kept whole as a single block of content.
	static let atomicBlocks: Set<String> = [
		"address", "blockquote", "dl", "figure", "h1", "h2", "h3", "h4", "h5", "h6", "ol", "p",
		"picture", "pre", "table", "ul", "video", "audio"
	]

	/// Elements whose presence makes a block worth keeping even without text.
	static let media: Set<String> = ["img", "picture", "video", "audio"]

}
