// swift-tools-version: 6.2

import PackageDescription

let package = Package(
	name: "VinContentExtractor",
	platforms: [
		.macOS(.v26),
		.iOS(.v26),
		.visionOS(.v26),
		.watchOS(.v26),
		.tvOS(.v26)
	],
	products: [
		.library(
			name: "VinContentExtractor",
			targets: ["VinContentExtractor"]),
	],
	targets: [
		.target(
			name: "VinContentExtractor"
		),
		.testTarget(
			name: "VinContentExtractorTests",
			dependencies: ["VinContentExtractor"]
		),
	]
)
