import Foundation

/// High-speed UTF-16 line-start offset index supporting O(log n) `(line, column)` queries,
/// O(1) 1-based line range lookups, and incremental edits without full-document rescans.
public struct LineIndex: Equatable, Sendable {
    /// UTF-16 start offset of each 1-based line (`lineStarts[0] == 0`).
    public private(set) var lineStarts: [Int]
    public private(set) var utf16Length: Int

    public static let empty = LineIndex(lineStarts: [0], utf16Length: 0)

    public init(lineStarts: [Int], utf16Length: Int) {
        self.lineStarts = lineStarts.isEmpty ? [0] : lineStarts
        self.utf16Length = max(0, utf16Length)
    }

    public init(_ text: String) {
        let ns = text as NSString
        let len = ns.length
        self.utf16Length = len
        if len == 0 {
            self.lineStarts = [0]
            return
        }
        var starts: [Int] = [0]
        starts.reserveCapacity(max(16, len / 42))
        Self.collectLineStarts(in: ns, range: NSRange(location: 0, length: len), into: &starts)
        self.lineStarts = starts
    }

    public var lineCount: Int {
        lineStarts.count
    }

    /// Converts a UTF-16 offset into 1-based `(line, column)` in O(log n) time.
    public func lineAndColumn(forUTF16Location utf16Location: Int) -> (line: Int, column: Int) {
        let clamped = max(0, min(utf16Location, utf16Length))
        let idx = lineIndexZeroBased(containing: clamped)
        let start = lineStarts[idx]
        return (idx + 1, clamped - start + 1)
    }

    /// Returns the UTF-16 start offset of a 1-based line in O(1) time.
    public func utf16Offset(forOneBasedLine oneBasedLine: Int) -> Int {
        guard !lineStarts.isEmpty else { return 0 }
        let idx = max(0, min(oneBasedLine - 1, lineStarts.count - 1))
        return lineStarts[idx]
    }

    /// Returns the full UTF-16 range of a 1-based line (including its trailing newline if present) in O(1) time.
    public func lineRange(forOneBasedLine oneBasedLine: Int) -> NSRange {
        guard !lineStarts.isEmpty else { return NSRange(location: 0, length: 0) }
        let idx = max(0, min(oneBasedLine - 1, lineStarts.count - 1))
        let start = lineStarts[idx]
        let end = (idx + 1 < lineStarts.count) ? lineStarts[idx + 1] : utf16Length
        return NSRange(location: start, length: max(0, end - start))
    }

    /// Computes the minimal changed UTF-16 span between `oldText` and `newText` in O(edited length)
    /// using fast chunked UTF-16 prefix/suffix matching.
    public static func changedUTF16Span(
        from oldText: NSString,
        to newText: NSString
    ) -> (oldRange: NSRange, newRange: NSRange)? {
        let oldLen = oldText.length
        let newLen = newText.length
        let minLen = min(oldLen, newLen)

        let chunkSize = 2048
        var prefix = 0
        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: chunkSize * 2) { buf in
            let oldPtr = buf.baseAddress!
            let newPtr = oldPtr.advanced(by: chunkSize)
            while prefix < minLen {
                let count = min(chunkSize, minLen - prefix)
                let r = NSRange(location: prefix, length: count)
                oldText.getCharacters(oldPtr, range: r)
                newText.getCharacters(newPtr, range: r)
                var matched = 0
                while matched < count && oldPtr[matched] == newPtr[matched] {
                    matched += 1
                }
                prefix += matched
                if matched < count {
                    break
                }
            }
        }

        if prefix == oldLen && prefix == newLen {
            return nil
        }

        let maxSuffix = minLen - prefix
        var suffix = 0
        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: chunkSize * 2) { buf in
            let oldPtr = buf.baseAddress!
            let newPtr = oldPtr.advanced(by: chunkSize)
            while suffix < maxSuffix {
                let count = min(chunkSize, maxSuffix - suffix)
                let oldR = NSRange(location: oldLen - suffix - count, length: count)
                let newR = NSRange(location: newLen - suffix - count, length: count)
                oldText.getCharacters(oldPtr, range: oldR)
                newText.getCharacters(newPtr, range: newR)
                var matched = 0
                while matched < count && oldPtr[count - 1 - matched] == newPtr[count - 1 - matched] {
                    matched += 1
                }
                suffix += matched
                if matched < count {
                    break
                }
            }
        }

        let oldChangedLen = oldLen - prefix - suffix
        let newChangedLen = newLen - prefix - suffix
        return (
            oldRange: NSRange(location: prefix, length: oldChangedLen),
            newRange: NSRange(location: prefix, length: newChangedLen)
        )
    }

    /// Incrementally updates the line index from `oldText` to `newText` without scanning unchanged prefixes/suffixes.
    public mutating func update(from oldText: String, to newText: String) {
        let oldNS = oldText as NSString
        let newNS = newText as NSString
        guard oldNS.length == utf16Length else {
            self = LineIndex(newText)
            return
        }
        guard let diff = Self.changedUTF16Span(from: oldNS, to: newNS) else {
            return
        }

        let oldStart = diff.oldRange.location
        let oldEnd = NSMaxRange(diff.oldRange)
        let delta = diff.newRange.length - diff.oldRange.length

        // All lineStarts strictly inside `(oldStart ... oldEnd)` came from newlines inside `oldRange`.
        let firstReplacedIdx = upperBound(for: oldStart)
        let afterReplacedIdx = upperBound(for: oldEnd)

        var insertedStarts: [Int] = []
        if diff.newRange.length > 0 {
            Self.collectLineStarts(in: newNS, range: diff.newRange, into: &insertedStarts)
        }

        if delta != 0 && afterReplacedIdx < lineStarts.count {
            for i in afterReplacedIdx..<lineStarts.count {
                lineStarts[i] += delta
            }
        }

        lineStarts.replaceSubrange(firstReplacedIdx..<afterReplacedIdx, with: insertedStarts)
        utf16Length = newNS.length
    }

    // MARK: - Private Fast Buffer Helpers

    private func lineIndexZeroBased(containing offset: Int) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) >> 1
            if lineStarts[mid] <= offset {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return low
    }

    /// Returns first index `i` (at least 1) where `lineStarts[i] > offset`, or `lineStarts.count`.
    private func upperBound(for offset: Int) -> Int {
        var low = 1
        var high = lineStarts.count
        while low < high {
            let mid = (low + high) >> 1
            if lineStarts[mid] <= offset {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private static func collectLineStarts(in ns: NSString, range: NSRange, into starts: inout [Int]) {
        guard range.length > 0 else { return }
        let chunkSize = 4096
        let end = NSMaxRange(range)
        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: chunkSize) { buf in
            let ptr = buf.baseAddress!
            var cursor = range.location
            while cursor < end {
                let count = min(chunkSize, end - cursor)
                ns.getCharacters(ptr, range: NSRange(location: cursor, length: count))
                for i in 0..<count where ptr[i] == 10 { // '\n'
                    starts.append(cursor + i + 1)
                }
                cursor += count
            }
        }
    }
}
