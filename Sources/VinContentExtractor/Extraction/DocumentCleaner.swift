//
//  DocumentCleaner.swift
//  VinContentExtractor
//

import Foundation

/// Removes elements that can never be part of an article's main content, such as
/// scripts, forms, navigation, and hidden elements.
///
/// The cleaner is intentionally conservative. Judging whether visible content
/// belongs to the article is left to the language model.
enum DocumentCleaner {

	private static let removedElements: Set<String> = [
		"applet", "base", "button", "canvas", "datalist", "dialog", "embed", "fieldset", "form", "frame",
		"frameset", "head", "iframe", "input", "label", "link", "map", "math", "menu", "meta", "nav",
		"noembed", "noframes", "noscript", "object", "option", "script", "select", "style", "svg",
		"template", "textarea", "title", "aside"
	]

	/// Landmark roles that mark page chrome rather than content.
	private static let removedRoles: Set<String> = [
		"alertdialog", "banner", "complementary", "contentinfo", "dialog", "menu", "menubar",
		"navigation", "search", "toolbar"
	]

	/// Returns the element to extract from — the `<body>` if there is one — after cleaning it in place.
	static func clean(_ document: HTMLNode) -> HTMLNode {
		let root = document.firstDescendant { $0.name == "body" } ?? document
		removeUnwantedChildren(of: root)
		return root
	}

	private static func removeUnwantedChildren(of node: HTMLNode) {
		node.removeChildren(where: shouldRemove)
		for child in node.children where child.isElement {
			removeUnwantedChildren(of: child)
		}
	}

	private static func shouldRemove(_ node: HTMLNode) -> Bool {
		guard node.isElement else {
			return false
		}

		if removedElements.contains(node.name) {
			return true
		}

		// Site-wide headers and footers are chrome, but an article's own header often
		// holds its title and lede, so keep those inside <article> or <main>.
		if node.name == "header" || node.name == "footer" {
			return !node.ancestors.contains { $0.name == "article" || $0.name == "main" }
		}

		if let role = node.attribute("role")?.lowercased(), removedRoles.contains(role) {
			return true
		}

		return isHidden(node)
	}

	private static func isHidden(_ node: HTMLNode) -> Bool {
		if node.attribute("hidden") != nil || node.attribute("aria-hidden")?.lowercased() == "true" {
			return true
		}

		guard let style = node.attribute("style")?.lowercased().replacing(" ", with: "") else {
			return false
		}
		return style.contains("display:none") || style.contains("visibility:hidden")
	}

}
