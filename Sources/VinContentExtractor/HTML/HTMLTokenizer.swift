//
//  HTMLTokenizer.swift
//  VinContentExtractor
//

import Foundation

/// Splits HTML source into start tags, end tags, and text.
///
/// This is a forgiving tokenizer modeled loosely on the HTML5 spec. Comments,
/// doctypes, and processing instructions are skipped. It works on UTF-8 bytes
/// because every character with syntactic meaning in HTML is ASCII.
struct HTMLTokenizer {

	enum Token: Equatable {
		case text(String)
		case startTag(name: String, attributes: [HTMLAttribute], selfClosing: Bool)
		case endTag(name: String)
	}

	/// Elements whose contents are raw text rather than markup.
	private static let rawTextElements: Set<String> = [
		"script", "style", "textarea", "title", "xmp", "iframe", "noembed", "noframes"
	]

	private let bytes: [UInt8]
	private var index = 0
	private var pendingRawTextElement: String?

	init(_ html: String) {
		bytes = Array(html.utf8)
	}

	mutating func next() -> Token? {
		if let rawTextElement = pendingRawTextElement {
			pendingRawTextElement = nil
			let start = index
			index = closingTagIndex(for: rawTextElement) ?? bytes.count
			if index > start {
				return .text(string(start..<index))
			}
		}

		while index < bytes.count {
			if bytes[index] == .lessThan {
				switch readMarkup() {
				case .token(let token):
					return token
				case .skipped:
					continue
				case .notMarkup:
					break
				}
			}

			// Text runs to the next "<". A stray "<" that isn't markup is kept as text.
			let start = index
			index += 1
			while index < bytes.count, bytes[index] != .lessThan {
				index += 1
			}
			return .text(string(start..<index))
		}

		return nil
	}

}

// MARK: - Markup

private extension HTMLTokenizer {

	enum MarkupResult {
		case token(Token)
		case skipped
		case notMarkup
	}

	/// Reads the markup starting at the `<` at `index`.
	mutating func readMarkup() -> MarkupResult {
		guard index + 1 < bytes.count else {
			return .notMarkup
		}

		let next = bytes[index + 1]

		if next == .exclamation {
			if hasPrefix("<!--", at: index) {
				index = range(of: Array("-->".utf8), from: index + 4)?.upperBound ?? bytes.count
			} else {
				skipPast(.greaterThan)
			}
			return .skipped
		}

		if next == .questionMark {
			skipPast(.greaterThan)
			return .skipped
		}

		if next == .slash {
			guard index + 2 < bytes.count, bytes[index + 2].isASCIILetter else {
				skipPast(.greaterThan)
				return .skipped
			}
			index += 2
			let name = readTagName()
			skipPast(.greaterThan)
			return .token(.endTag(name: name))
		}

		guard next.isASCIILetter else {
			return .notMarkup
		}

		index += 1
		return .token(readStartTag())
	}

	mutating func readStartTag() -> Token {
		let name = readTagName()
		var attributes = [HTMLAttribute]()
		var selfClosing = false

		while index < bytes.count {
			skipWhitespace()
			guard index < bytes.count else {
				break
			}

			let byte = bytes[index]
			if byte == .greaterThan {
				index += 1
				break
			}
			if byte == .slash {
				index += 1
				if index < bytes.count, bytes[index] == .greaterThan {
					selfClosing = true
					index += 1
					break
				}
				continue
			}

			let nameStart = index
			while index < bytes.count, !bytes[index].isWhitespace, bytes[index] != .equals || index == nameStart,
				  bytes[index] != .greaterThan, bytes[index] != .slash {
				index += 1
			}
			let attributeName = string(nameStart..<index).lowercased()

			skipWhitespace()
			var value = ""
			if index < bytes.count, bytes[index] == .equals {
				index += 1
				skipWhitespace()
				value = readAttributeValue()
			}

			if !attributeName.isEmpty, !attributes.contains(where: { $0.name == attributeName }) {
				attributes.append(HTMLAttribute(name: attributeName, value: HTMLEntities.decode(value)))
			}
		}

		if Self.rawTextElements.contains(name), !selfClosing {
			pendingRawTextElement = name
		}

		return .startTag(name: name, attributes: attributes, selfClosing: selfClosing)
	}

	mutating func readTagName() -> String {
		let start = index
		while index < bytes.count, !bytes[index].isWhitespace, bytes[index] != .slash, bytes[index] != .greaterThan {
			index += 1
		}
		return string(start..<index).lowercased()
	}

	mutating func readAttributeValue() -> String {
		guard index < bytes.count else {
			return ""
		}

		let quote = bytes[index]
		if quote == .doubleQuote || quote == .singleQuote {
			index += 1
			let start = index
			while index < bytes.count, bytes[index] != quote {
				index += 1
			}
			let value = string(start..<index)
			if index < bytes.count {
				index += 1
			}
			return value
		}

		let start = index
		while index < bytes.count, !bytes[index].isWhitespace, bytes[index] != .greaterThan {
			index += 1
		}
		return string(start..<index)
	}

}

// MARK: - Scanning

private extension HTMLTokenizer {

	/// Finds the `<` of the closing tag for a raw text element, ignoring case.
	func closingTagIndex(for name: String) -> Int? {
		let nameBytes = Array(name.utf8)
		var searchIndex = index

		while let match = range(of: [.lessThan, .slash], from: searchIndex) {
			let nameStart = match.upperBound
			let nameEnd = nameStart + nameBytes.count
			guard nameEnd <= bytes.count else {
				return nil
			}

			let matchesName = zip(bytes[nameStart..<nameEnd], nameBytes).allSatisfy { $0.asciiLowercased == $1 }
			let terminated = nameEnd == bytes.count || bytes[nameEnd].isWhitespace || bytes[nameEnd] == .greaterThan || bytes[nameEnd] == .slash
			if matchesName, terminated {
				return match.lowerBound
			}
			searchIndex = match.upperBound
		}

		return nil
	}

	func range(of pattern: [UInt8], from start: Int) -> Range<Int>? {
		guard let first = pattern.first, start < bytes.count else {
			return nil
		}
		var position = start
		while position + pattern.count <= bytes.count {
			if bytes[position] == first, bytes[position..<(position + pattern.count)].elementsEqual(pattern) {
				return position..<(position + pattern.count)
			}
			position += 1
		}
		return nil
	}

	func hasPrefix(_ prefix: String, at position: Int) -> Bool {
		let prefixBytes = Array(prefix.utf8)
		guard position + prefixBytes.count <= bytes.count else {
			return false
		}
		return bytes[position..<(position + prefixBytes.count)].elementsEqual(prefixBytes)
	}

	mutating func skipPast(_ byte: UInt8) {
		while index < bytes.count, bytes[index] != byte {
			index += 1
		}
		index = min(index + 1, bytes.count)
	}

	mutating func skipWhitespace() {
		while index < bytes.count, bytes[index].isWhitespace {
			index += 1
		}
	}

	func string(_ range: Range<Int>) -> String {
		String(decoding: bytes[range], as: UTF8.self)
	}

}

// MARK: - Byte Helpers

private extension UInt8 {

	static let lessThan = UInt8(ascii: "<")
	static let greaterThan = UInt8(ascii: ">")
	static let slash = UInt8(ascii: "/")
	static let exclamation = UInt8(ascii: "!")
	static let questionMark = UInt8(ascii: "?")
	static let equals = UInt8(ascii: "=")
	static let doubleQuote = UInt8(ascii: "\"")
	static let singleQuote = UInt8(ascii: "'")

	var isWhitespace: Bool {
		self == 0x20 || self == 0x09 || self == 0x0A || self == 0x0C || self == 0x0D
	}

	var isASCIILetter: Bool {
		(0x41...0x5A).contains(self) || (0x61...0x7A).contains(self)
	}

	var asciiLowercased: UInt8 {
		(0x41...0x5A).contains(self) ? self + 0x20 : self
	}

}
