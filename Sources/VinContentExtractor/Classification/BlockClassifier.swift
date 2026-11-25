//
//  BlockClassifier.swift
//  VinContentExtractor
//

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Uses the on-device language model to decide which blocks are main content.
struct BlockClassifier {

	/// Characters per token used when budgeting prompts. English averages three
	/// to four; a lower value leaves headroom for numbers and punctuation.
	private static let charactersPerToken = 3

	/// Tokens held back from the context window for instructions and the reply.
	private static let reservedTokens = 1_500

	static var isAvailable: Bool {
		#if canImport(FoundationModels)
		SystemLanguageModel.default.isAvailable
		#else
		false
		#endif
	}

	/// Returns the numbers of the blocks that make up the page's main content.
	func mainContentBlockNumbers(in blocks: [ContentBlock], title: String?) async throws -> Set<Int> {
		#if canImport(FoundationModels)
		// Classification only needs the model to read text and echo numbers back, so
		// permissive guardrails let it handle news stories about sensitive subjects.
		let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
		guard model.isAvailable else {
			throw ContentExtractorError.modelUnavailable
		}

		let characterBudget = max(1_000, (model.contextSize - Self.reservedTokens) * Self.charactersPerToken)
		var selected = Set<Int>()
		for chunk in BlockPrompt.chunks(of: blocks, characterBudget: characterBudget) {
			try Task.checkCancellation()
			selected.formUnion(try await classify(chunk, model: model, title: title, totalBlocks: blocks.count))
		}
		return selected
		#else
		throw ContentExtractorError.modelUnavailable
		#endif
	}

	#if canImport(FoundationModels)
	private func classify(_ chunk: ArraySlice<ContentBlock>,
						  model: SystemLanguageModel,
						  title: String?,
						  totalBlocks: Int) async throws -> Set<Int> {
		guard let first = chunk.first?.number, let last = chunk.last?.number else {
			return []
		}

		// Each chunk gets a fresh session so earlier chunks don't use up the context window.
		let session = LanguageModelSession(model: model, instructions: BlockPrompt.instructions)
		let prompt = BlockPrompt.prompt(for: chunk, title: title, totalBlocks: totalBlocks)

		do {
			let response = try await session.respond(to: prompt, options: GenerationOptions(samplingMode: .greedy))
			// A reply without numbers is a refusal written as text.
			return BlockSelectionParser.numbers(in: response.content, validNumbers: first...last)
				?? HeuristicBlockSelector.select(from: chunk)
		} catch LanguageModelSession.GenerationError.exceededContextWindowSize where chunk.count > 1 {
			// The estimate was too optimistic for this text, so try again in halves.
			let middle = chunk.startIndex + chunk.count / 2
			let firstHalf = try await classify(chunk[..<middle], model: model, title: title, totalBlocks: totalBlocks)
			let secondHalf = try await classify(chunk[middle...], model: model, title: title, totalBlocks: totalBlocks)
			return firstHalf.union(secondHalf)
		} catch let error as LanguageModelSession.GenerationError {
			switch error {
			case .guardrailViolation, .refusal, .unsupportedLanguageOrLocale, .exceededContextWindowSize:
				return HeuristicBlockSelector.select(from: chunk)
			default:
				throw error
			}
		}
	}
	#endif

}
