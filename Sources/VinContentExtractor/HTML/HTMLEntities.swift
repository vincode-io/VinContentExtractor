//
//  HTMLEntities.swift
//  VinContentExtractor
//

import Foundation

/// Decodes and encodes HTML character references.
enum HTMLEntities {

	/// Decodes numeric character references and the common named ones.
	/// Unknown references are left as they are.
	static func decode(_ string: String) -> String {
		guard string.contains("&") else {
			return string
		}

		let scalars = Array(string.unicodeScalars)
		var result = String.UnicodeScalarView()
		var index = 0

		while index < scalars.count {
			let scalar = scalars[index]
			guard scalar == "&", let (decoded, length) = reference(in: scalars, at: index) else {
				result.append(scalar)
				index += 1
				continue
			}
			result.append(contentsOf: decoded.unicodeScalars)
			index += length
		}

		return String(result)
	}

	/// Escapes text so it can be used as an attribute value in double quotes.
	static func encodeAttribute(_ string: String) -> String {
		string
			.replacing("&", with: "&amp;")
			.replacing("\"", with: "&quot;")
			.replacing("<", with: "&lt;")
			.replacing(">", with: "&gt;")
	}

	/// Parses the character reference starting at the `&` at `start`, returning the
	/// decoded text and the number of scalars it occupied.
	private static func reference(in scalars: [Unicode.Scalar], at start: Int) -> (String, Int)? {
		var index = start + 1
		guard index < scalars.count else {
			return nil
		}

		if scalars[index] == "#" {
			index += 1
			var radix = 10
			if index < scalars.count, scalars[index] == "x" || scalars[index] == "X" {
				radix = 16
				index += 1
			}
			var digits = ""
			while index < scalars.count, digits.count < 8, scalars[index].properties.isASCIIHexDigit {
				if radix == 10, !("0"..."9").contains(scalars[index]) {
					break
				}
				digits.unicodeScalars.append(scalars[index])
				index += 1
			}
			guard !digits.isEmpty, let value = UInt32(digits, radix: radix) else {
				return nil
			}
			if index < scalars.count, scalars[index] == ";" {
				index += 1
			}
			// Browsers map NUL and out-of-range values to the replacement character.
			let decoded = Unicode.Scalar(value).flatMap { $0 == "\0" ? nil : $0 } ?? "\u{FFFD}"
			return (String(decoded), index - start)
		}

		var name = ""
		while index < scalars.count, name.count < 32, scalars[index].properties.isAlphabetic || ("0"..."9").contains(scalars[index]) {
			name.unicodeScalars.append(scalars[index])
			index += 1
		}

		guard let decoded = namedEntities[name] else {
			return nil
		}

		if index < scalars.count, scalars[index] == ";" {
			return (decoded, index + 1 - start)
		}

		// A few legacy references are allowed without the trailing semicolon.
		guard legacyEntities.contains(name) else {
			return nil
		}
		return (decoded, index - start)
	}

	private static let legacyEntities: Set<String> = ["amp", "lt", "gt", "quot", "nbsp", "copy", "reg"]

	private static let namedEntities: [String: String] = [
		"amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
		"ensp": "\u{2002}", "emsp": "\u{2003}", "thinsp": "\u{2009}", "zwnj": "\u{200C}", "zwj": "\u{200D}",
		"lrm": "\u{200E}", "rlm": "\u{200F}", "shy": "\u{00AD}",
		"ndash": "–", "mdash": "—", "hyphen": "‐", "minus": "−",
		"lsquo": "‘", "rsquo": "’", "sbquo": "‚", "ldquo": "“", "rdquo": "”", "bdquo": "„",
		"laquo": "«", "raquo": "»", "lsaquo": "‹", "rsaquo": "›",
		"hellip": "…", "middot": "·", "bull": "•", "prime": "′", "Prime": "″",
		"dagger": "†", "Dagger": "‡", "permil": "‰", "sect": "§", "para": "¶",
		"copy": "©", "reg": "®", "trade": "™", "deg": "°", "plusmn": "±", "times": "×", "divide": "÷",
		"frac12": "½", "frac14": "¼", "frac34": "¾", "sup1": "¹", "sup2": "²", "sup3": "³",
		"micro": "µ", "not": "¬", "iexcl": "¡", "iquest": "¿", "ordf": "ª", "ordm": "º",
		"cent": "¢", "pound": "£", "yen": "¥", "euro": "€", "curren": "¤",
		"larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "harr": "↔",
		"le": "≤", "ge": "≥", "ne": "≠", "asymp": "≈", "infin": "∞", "sum": "∑", "prod": "∏", "radic": "√",
		"hearts": "♥", "check": "✓", "star": "☆",
		"Agrave": "À", "Aacute": "Á", "Acirc": "Â", "Atilde": "Ã", "Auml": "Ä", "Aring": "Å", "AElig": "Æ",
		"Ccedil": "Ç", "Egrave": "È", "Eacute": "É", "Ecirc": "Ê", "Euml": "Ë",
		"Igrave": "Ì", "Iacute": "Í", "Icirc": "Î", "Iuml": "Ï", "ETH": "Ð", "Ntilde": "Ñ",
		"Ograve": "Ò", "Oacute": "Ó", "Ocirc": "Ô", "Otilde": "Õ", "Ouml": "Ö", "Oslash": "Ø",
		"Ugrave": "Ù", "Uacute": "Ú", "Ucirc": "Û", "Uuml": "Ü", "Yacute": "Ý", "THORN": "Þ", "szlig": "ß",
		"agrave": "à", "aacute": "á", "acirc": "â", "atilde": "ã", "auml": "ä", "aring": "å", "aelig": "æ",
		"ccedil": "ç", "egrave": "è", "eacute": "é", "ecirc": "ê", "euml": "ë",
		"igrave": "ì", "iacute": "í", "icirc": "î", "iuml": "ï", "eth": "ð", "ntilde": "ñ",
		"ograve": "ò", "oacute": "ó", "ocirc": "ô", "otilde": "õ", "ouml": "ö", "oslash": "ø",
		"ugrave": "ù", "uacute": "ú", "ucirc": "û", "uuml": "ü", "yacute": "ý", "thorn": "þ", "yuml": "ÿ",
		"OElig": "Œ", "oelig": "œ", "Scaron": "Š", "scaron": "š", "Yuml": "Ÿ", "fnof": "ƒ",
		"Alpha": "Α", "Beta": "Β", "Gamma": "Γ", "Delta": "Δ", "Omega": "Ω",
		"alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "lambda": "λ",
		"mu": "μ", "pi": "π", "sigma": "σ", "tau": "τ", "phi": "φ", "omega": "ω",
	]

}
