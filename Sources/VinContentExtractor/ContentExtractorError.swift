//
//  ContentExtractorError.swift
//  VinContentExtractor
//

import Foundation

/// Errors thrown by `ContentExtractor`.
public enum ContentExtractorError: Error, Sendable, Equatable {
	/// The on-device language model can't be used on this device, or Apple Intelligence is turned off.
	case modelUnavailable
}
