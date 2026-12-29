import Foundation

public struct DocumentSearchOptions: Equatable, Hashable, Sendable {
    public var caseSensitive: Bool
    public var useRegex: Bool
    public var wholeWord: Bool

    public init(
        caseSensitive: Bool = false,
        useRegex: Bool = false,
        wholeWord: Bool = false
    ) {
        self.caseSensitive = caseSensitive
        self.useRegex = useRegex
        self.wholeWord = wholeWord
    }
}

public struct DocumentSearchMatch: Equatable, Hashable, Sendable {
    public let range: NSRange
    public let line: Int

    public init(range: NSRange, line: Int) {
        self.range = range
        self.line = line
    }
}

public struct DocumentSearchResult: Equatable, Sendable {
    public let matches: [DocumentSearchMatch]
    public let errorMessage: String?

    public static let empty = DocumentSearchResult(matches: [], errorMessage: nil)

    public init(matches: [DocumentSearchMatch], errorMessage: String? = nil) {
        self.matches = matches
        self.errorMessage = errorMessage
    }
}

public enum DocumentSearchEngine {
    /// Compiles a search query and options into an `NSRegularExpression`.
    public static func makeRegex(
        query: String,
        options: DocumentSearchOptions
    ) throws -> NSRegularExpression {
        let basePattern = options.useRegex
            ? query
            : NSRegularExpression.escapedPattern(for: query)
        let pattern: String
        if options.wholeWord {
            pattern = #"(?<![\p{L}\p{N}_])(?:"# + basePattern + #")(?![\p{L}\p{N}_])"#
        } else {
            pattern = basePattern
        }

        var regexOptions: NSRegularExpression.Options = [.anchorsMatchLines]
        if !options.caseSensitive {
            regexOptions.insert(.caseInsensitive)
        }
        return try NSRegularExpression(pattern: pattern, options: regexOptions)
    }

    /// Finds all non-empty UTF-16 match ranges in `text`, annotated with 1-based line numbers.
    public static func search(
        query: String,
        in text: String,
        options: DocumentSearchOptions = DocumentSearchOptions()
    ) -> DocumentSearchResult {
        guard !query.isEmpty else { return .empty }
        let ns = text as NSString
        guard ns.length > 0 else { return .empty }

        let regex: NSRegularExpression
        do {
            regex = try makeRegex(query: query, options: options)
        } catch {
            return DocumentSearchResult(matches: [], errorMessage: error.localizedDescription)
        }

        let fullRange = NSRange(location: 0, length: ns.length)
        let rawMatches = regex.matches(in: text, options: [], range: fullRange)
        if rawMatches.isEmpty { return .empty }

        let lineStarts = computeLineStarts(in: ns)
        var results: [DocumentSearchMatch] = []
        results.reserveCapacity(rawMatches.count)

        for match in rawMatches where match.range.length > 0 {
            let line = oneBasedLine(forUTF16Location: match.range.location, lineStarts: lineStarts)
            results.append(DocumentSearchMatch(range: match.range, line: line))
        }

        return DocumentSearchResult(matches: results, errorMessage: nil)
    }

    /// Returns the index of the first match at or after `utf16Location`, wrapping to `0` if needed.
    public static func nearestMatchIndex(
        in matches: [DocumentSearchMatch],
        fromUTF16Location location: Int
    ) -> Int? {
        guard !matches.isEmpty else { return nil }
        if let idx = matches.firstIndex(where: { NSMaxRange($0.range) > location && $0.range.location <= location }) {
            return idx
        }
        if let idx = matches.firstIndex(where: { $0.range.location >= location }) {
            return idx
        }
        return 0
    }

    /// Computes a `TextReplacement` for a single match range (expanding regex capture templates if `useRegex` is enabled).
    public static func replaceMatch(
        in text: String,
        matchRange: NSRange,
        query: String,
        replacement: String,
        options: DocumentSearchOptions = DocumentSearchOptions()
    ) -> TextReplacement? {
        let ns = text as NSString
        guard matchRange.location >= 0,
              matchRange.length > 0,
              NSMaxRange(matchRange) <= ns.length else {
            return nil
        }

        let resolvedText: String
        if options.useRegex {
            guard let regex = try? makeRegex(query: query, options: options) else { return nil }
            let matches = regex.matches(
                in: text,
                options: [.withTransparentBounds, .withoutAnchoringBounds],
                range: matchRange
            )
            guard let exact = matches.first(where: { $0.range == matchRange }) else {
                return nil
            }
            resolvedText = regex.replacementString(for: exact, in: text, offset: 0, template: replacement)
        } else {
            resolvedText = replacement
        }

        let newLen = (resolvedText as NSString).length
        return TextReplacement(
            replaceRange: matchRange,
            replacementText: resolvedText,
            newSelectedRange: NSRange(location: matchRange.location, length: newLen)
        )
    }

    /// Computes a single atomic `TextReplacement` replacing all non-empty matches in `text`.
    public static func replaceAll(
        in text: String,
        query: String,
        replacement: String,
        options: DocumentSearchOptions = DocumentSearchOptions()
    ) -> (replacement: TextReplacement, count: Int)? {
        guard !query.isEmpty else { return nil }
        let ns = text as NSString
        guard ns.length > 0 else { return nil }
        guard let regex = try? makeRegex(query: query, options: options) else { return nil }

        let fullRange = NSRange(location: 0, length: ns.length)
        let rawMatches = regex.matches(in: text, options: [], range: fullRange)
            .filter { $0.range.length > 0 }
        guard !rawMatches.isEmpty else { return nil }

        let mutable = NSMutableString(string: text)
        for match in rawMatches.reversed() {
            let piece = options.useRegex
                ? regex.replacementString(for: match, in: text, offset: 0, template: replacement)
                : replacement
            mutable.replaceCharacters(in: match.range, with: piece)
        }

        let updated = mutable as String
        let rep = TextReplacement(
            replaceRange: fullRange,
            replacementText: updated,
            newSelectedRange: NSRange(location: min(rawMatches[0].range.location, (updated as NSString).length), length: 0)
        )
        return (rep, rawMatches.count)
    }

    // MARK: - Line Number Lookup Helpers

    private static func computeLineStarts(in ns: NSString) -> [Int] {
        var starts: [Int] = [0]
        let len = ns.length
        var i = 0
        while i < len {
            if ns.character(at: i) == 0x0A { // '\n'
                starts.append(i + 1)
            }
            i += 1
        }
        return starts
    }

    private static func oneBasedLine(forUTF16Location loc: Int, lineStarts: [Int]) -> Int {
        var lo = 0
        var hi = lineStarts.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lineStarts[mid] <= loc {
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return max(1, hi + 1)
    }
}
