//
//  String+Whitespace.swift
//  VinContentExtractor
//

import Foundation

extension String {

	/// The string with runs of whitespace, including non-breaking spaces, replaced
	/// by a single space and leading and trailing whitespace removed.
	var collapsingWhitespace: String {
		split(whereSeparator: \.isWhitespace).joined(separator: " ")
	}

}
