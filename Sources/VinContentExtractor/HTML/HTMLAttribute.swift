//
//  HTMLAttribute.swift
//  VinContentExtractor
//

import Foundation

/// An attribute on an `HTMLNode` element. The value is stored entity-decoded.
struct HTMLAttribute: Equatable {
	let name: String
	var value: String
}
