//
//  HTMLNode.swift
//  VinContentExtractor
//

import Foundation

/// A node in the lightweight document tree produced by `HTMLParser`.
///
/// Text nodes keep their original, still entity-encoded source so they can be
/// written back out unchanged. Attribute values are stored decoded.
final class HTMLNode {

	enum Kind {
		case document
		case element
		case text
	}

	let kind: Kind
	/// The lowercased tag name for elements; empty for other kinds.
	let name: String
	var attributes: [HTMLAttribute]
	/// The raw source text for text nodes; empty for other kinds.
	let rawText: String
	private(set) var children = [HTMLNode]()
	private(set) weak var parent: HTMLNode?

	/// Creates a document (root) node.
	init() {
		self.kind = .document
		self.name = ""
		self.attributes = []
		self.rawText = ""
	}

	init(element name: String, attributes: [HTMLAttribute] = []) {
		self.kind = .element
		self.name = name
		self.attributes = attributes
		self.rawText = ""
	}

	init(text: String) {
		self.kind = .text
		self.name = ""
		self.attributes = []
		self.rawText = text
	}

	var isElement: Bool {
		kind == .element
	}

	var isText: Bool {
		kind == .text
	}

	func appendChild(_ child: HTMLNode) {
		child.parent = self
		children.append(child)
	}

	/// Removes every child matching `shouldRemove`, without descending into them.
	func removeChildren(where shouldRemove: (HTMLNode) -> Bool) {
		children.removeAll { child in
			let remove = shouldRemove(child)
			if remove {
				child.parent = nil
			}
			return remove
		}
	}

	func attribute(_ name: String) -> String? {
		attributes.first { $0.name == name }?.value
	}

	func setAttribute(_ name: String, to value: String) {
		if let index = attributes.firstIndex(where: { $0.name == name }) {
			attributes[index].value = value
		} else {
			attributes.append(HTMLAttribute(name: name, value: value))
		}
	}

	/// The decoded text of this node and all of its descendants.
	///
	/// Unlike the DOM's `textContent`, block-level elements and `<br>` are separated by
	/// line breaks so that text from adjacent blocks, like list items, doesn't run together.
	var textContent: String {
		switch kind {
		case .text:
			return HTMLEntities.decode(rawText)
		case .document, .element:
			var result = ""
			appendText(to: &result)
			return result
		}
	}

	private func appendText(to result: inout String) {
		for child in children {
			if child.isText {
				result += HTMLEntities.decode(child.rawText)
			} else if child.name == "br" {
				result += "\n"
			} else if HTMLElements.inline.contains(child.name) {
				child.appendText(to: &result)
			} else {
				result += "\n"
				child.appendText(to: &result)
				result += "\n"
			}
		}
	}

	/// The class names and id of the element, lowercased.
	var classAndID: String {
		[attribute("class"), attribute("id")]
			.compactMap { $0 }
			.joined(separator: " ")
			.lowercased()
	}

	var ancestors: some Sequence<HTMLNode> {
		sequence(first: self) { $0.parent }.dropFirst()
	}

	/// Calls `body` on every descendant in document order.
	func forEachDescendant(_ body: (HTMLNode) -> Void) {
		for child in children {
			body(child)
			child.forEachDescendant(body)
		}
	}

	func descendants(named name: String) -> [HTMLNode] {
		var result = [HTMLNode]()
		forEachDescendant { node in
			if node.name == name {
				result.append(node)
			}
		}
		return result
	}

	func firstDescendant(where predicate: (HTMLNode) -> Bool) -> HTMLNode? {
		for child in children {
			if predicate(child) {
				return child
			}
			if let match = child.firstDescendant(where: predicate) {
				return match
			}
		}
		return nil
	}

}
