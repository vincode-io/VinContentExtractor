//
//  HeuristicBlockSelector.swift
//  VinContentExtractor
//

import Foundation

/// A simple fallback used for a group of blocks when the language model declines to
/// classify it, such as when the text trips its safety guardrails.
enum HeuristicBlockSelector {

	static func select(from blocks: some Collection<ContentBlock>) -> Set<Int> {
		Set(blocks.filter(isLikelyContent).map(\.number))
	}

	private static func isLikelyContent(_ block: ContentBlock) -> Bool {
		guard block.linkDensity < 0.35 else {
			return false
		}
		switch block.tag {
		case "p", ContentBlock.looseTextTag:
			return block.text.count >= 80
		case "blockquote", "pre", "table", "ol", "ul":
			return block.text.count >= 40
		default:
			return false
		}
	}

}
