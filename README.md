# VinContentExtractor

Extracts the main content of a web page using Apple's on-device language model. It's a replacement for VinReadability, which wraps Mozilla's readability.js in JavaScriptCore.

## Usage

```swift
import VinContentExtractor

let extractor = ContentExtractor()
if let article = try await extractor.extract(html: html, url: pageURL) {
	print(article.title, article.byline, article.content)
}
```

`ContentExtractor.isAvailable` reports whether the model can be used. `extract(html:url:)` throws `ContentExtractorError.modelUnavailable` on devices without Apple Intelligence, or when it's turned off.

## How It Works

1. **Parse.** A small, forgiving HTML parser (`HTML/`) builds a lightweight tree. No third-party dependencies are used.
2. **Metadata.** The title, byline, excerpt, site name, language, and publish date come from `<meta>` tags, schema.org JSON-LD, and well-known elements.
3. **Clean.** Scripts, forms, navigation, site headers and footers, and hidden elements are removed.
4. **Segment.** The page is flattened into numbered, paragraph-sized blocks.
5. **Classify.** The model gets one line per block (tag, container, and a short preview of the text), at most 20 blocks per request, and replies with the numbers of the article blocks.
6. **Refine.** Lone headings and images between selected blocks are filled back in, a heading that repeats the title is dropped, and trailing page chrome is trimmed. The lead image is restored if the model left it out. Hero images often have no alt text, so the model sees only "image". The lead image is found by matching the page's `og:image`, or failing that, by taking an image directly above the first paragraph.
7. **Assemble.** The selected blocks are written out as clean HTML. Presentational attributes are stripped, lazily loaded images get their real source, and relative URLs are made absolute.

The model replies in plain text rather than through guided generation (`@Generable`). That lets the session use `.permissiveContentTransformations` guardrails, so news stories about sensitive subjects still get extracted. If the model refuses a group of blocks, or the page language isn't supported, a simple heuristic selects that group instead.

## Testing

```bash
swift test
```

The end-to-end tests in `ContentExtractorTests` run only when Apple Intelligence is available.
