//
//  BlockSelectionParser.swift
//  VinContentExtractor
//

import Foundation

/// Reads block numbers out of the language model's reply, such as `1, 3-7, 9`.
enum BlockSelectionParser {

	/// Returns the block numbers in `reply` that fall within `validNumbers`, or `nil`
	/// if the reply isn't a list of numbers (for example, if the model refused).
	static func numbers(in reply: String, validNumbers: ClosedRange<Int>) -> Set<Int>? {
		let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
		if trimmed.lowercased() == "none" {
			return []
		}

		// Ranges may be written with a hyphen, en dash, or the word "to".
		let normalized = reply
			.replacing("–", with: "-")
			.replacing("—", with: "-")
			.replacing(" to ", with: "-")

		var numbers = Set<Int>()
		var foundAny = false

		for item in normalized.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline }) {
			let bounds = item
				.split(separator: "-", maxSplits: 1)
				.map { $0.filter(\.isNumber) }
				.compactMap { Int($0) }

			switch bounds.count {
			case 1:
				foundAny = true
				if validNumbers.contains(bounds[0]) {
					numbers.insert(bounds[0])
				}
			case 2 where bounds[0] <= bounds[1]:
				foundAny = true
				let range = bounds[0]...bounds[1]
				if range.overlaps(validNumbers) {
					numbers.formUnion(range.clamped(to: validNumbers))
				}
			default:
				continue
			}
		}

		return foundAny ? numbers : nil
	}

}
