//
//  HTMLParser.swift
//  VinContentExtractor
//

import Foundation

/// Builds an `HTMLNode` tree from HTML source.
///
/// This doesn't implement the full HTML5 tree construction algorithm. It handles
/// void elements, unclosed tags, and the common implied end tags (paragraphs,
/// list items, table cells) closely enough for content extraction.
enum HTMLParser {

	static func parse(_ html: String) -> HTMLNode {
		var builder = TreeBuilder()
		var tokenizer = HTMLTokenizer(html)
		while let token = tokenizer.next() {
			builder.process(token)
		}
		return builder.document
	}

}

// MARK: - TreeBuilder

private struct TreeBuilder {

	let document = HTMLNode()
	private var openElements: [HTMLNode]

	init() {
		openElements = [document]
	}

	private var currentNode: HTMLNode {
		openElements[openElements.count - 1]
	}

	private var isInForeignContent: Bool {
		openElements.contains { $0.name == "svg" || $0.name == "math" }
	}

	mutating func process(_ token: HTMLTokenizer.Token) {
		switch token {
		case .text(let text):
			currentNode.appendChild(HTMLNode(text: text))

		case .startTag(let name, let attributes, let selfClosing):
			closeElementsImplied(by: name)
			let element = HTMLNode(element: name, attributes: attributes)
			currentNode.appendChild(element)

			// HTML ignores the self-closing flag except on void elements and inside SVG or MathML.
			let isClosed = HTMLElements.void.contains(name) || (selfClosing && isInForeignContent)
			if !isClosed {
				openElements.append(element)
			}

		case .endTag(let name):
			guard !HTMLElements.void.contains(name),
				  let index = openElements.lastIndex(where: { $0.name == name }),
				  index > 0 else {
				return
			}
			openElements.removeSubrange(index...)
		}
	}

	/// Closes elements that a new start tag implicitly ends, such as an open `<p>` before a `<div>`.
	private mutating func closeElementsImplied(by name: String) {
		if HTMLElements.closesParagraph.contains(name) {
			close(["p"], stoppingAt: HTMLElements.scopeBoundaries)
		}

		switch name {
		case "li":
			close(["li"], stoppingAt: HTMLElements.scopeBoundaries.union(["ul", "ol"]))
		case "dt", "dd":
			close(["dt", "dd"], stoppingAt: HTMLElements.scopeBoundaries.union(["dl"]))
		case "tr":
			close(["tr"], stoppingAt: ["table", "thead", "tbody", "tfoot"])
		case "td", "th":
			close(["td", "th"], stoppingAt: ["table", "tr"])
		case "thead", "tbody", "tfoot":
			close(["thead", "tbody", "tfoot"], stoppingAt: ["table"])
		case "option":
			close(["option"], stoppingAt: ["select", "datalist"])
		case "h1", "h2", "h3", "h4", "h5", "h6":
			if HTMLElements.headings.contains(currentNode.name) {
				openElements.removeLast()
			}
		default:
			break
		}
	}

	/// Pops the innermost open element named in `names`, along with everything inside it,
	/// unless a boundary element is reached first.
	private mutating func close(_ names: Set<String>, stoppingAt boundaries: Set<String>) {
		for index in openElements.indices.dropFirst().reversed() {
			let name = openElements[index].name
			if names.contains(name) {
				openElements.removeSubrange(index...)
				return
			}
			if boundaries.contains(name) {
				return
			}
		}
	}

}
