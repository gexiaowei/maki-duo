import Foundation

public enum MinimalTextDiff {
    /// Computes the minimal `TextReplacement` transforming `oldText` into `newText`,
    /// preserving the user's logical cursor/selection position across whitespace & formatting changes.
    public static func computeMinimalReplacement(
        from oldText: String,
        to newText: String,
        preservingSelection oldSelection: NSRange
    ) -> TextReplacement? {
        let oldNS = oldText as NSString
        let newNS = newText as NSString
        guard let diff = LineIndex.changedUTF16Span(from: oldNS, to: newNS) else {
            return nil
        }

        let replacementSlice = newNS.substring(with: diff.newRange)
        let newStart = mapUTF16Offset(
            oldSelection.location,
            oldNS: oldNS,
            newNS: newNS,
            oldDiffRange: diff.oldRange,
            newDiffRange: diff.newRange
        )
        let newEnd: Int
        if oldSelection.length == 0 {
            newEnd = newStart
        } else {
            newEnd = max(
                newStart,
                mapUTF16Offset(
                    NSMaxRange(oldSelection),
                    oldNS: oldNS,
                    newNS: newNS,
                    oldDiffRange: diff.oldRange,
                    newDiffRange: diff.newRange
                )
            )
        }

        return TextReplacement(
            replaceRange: diff.oldRange,
            replacementText: replacementSlice,
            newSelectedRange: NSRange(location: newStart, length: newEnd - newStart)
        )
    }

    private static func mapUTF16Offset(
        _ oldOffset: Int,
        oldNS: NSString,
        newNS: NSString,
        oldDiffRange: NSRange,
        newDiffRange: NSRange
    ) -> Int {
        let clamped = max(0, min(oldOffset, oldNS.length))
        if clamped <= oldDiffRange.location {
            return clamped
        }
        let oldDiffEnd = NSMaxRange(oldDiffRange)
        if clamped >= oldDiffEnd {
            let delta = newDiffRange.length - oldDiffRange.length
            return max(0, min(newNS.length, clamped + delta))
        }

        // Inside changed region: map by non-whitespace UTF-16 code-unit rank so CJK space / table alignment
        // insertions keep the cursor anchored to the exact word/character being edited.
        let targetNonWSCount = countNonWhitespaceUnits(
            in: oldNS,
            range: NSRange(location: oldDiffRange.location, length: clamped - oldDiffRange.location)
        )
        if targetNonWSCount == 0 {
            return newDiffRange.location
        }

        var seenNonWS = 0
        let newDiffEnd = NSMaxRange(newDiffRange)
        var cursor = newDiffRange.location
        while cursor < newDiffEnd {
            let ch = newNS.character(at: cursor)
            if !isASCIIOrUnicodeWhitespace(ch) {
                seenNonWS += 1
                if seenNonWS == targetNonWSCount {
                    return min(newDiffEnd, cursor + 1)
                }
            }
            cursor += 1
        }
        return newDiffEnd
    }

    private static func countNonWhitespaceUnits(in ns: NSString, range: NSRange) -> Int {
        guard range.length > 0 else { return 0 }
        var count = 0
        let end = NSMaxRange(range)
        var idx = range.location
        while idx < end {
            if !isASCIIOrUnicodeWhitespace(ns.character(at: idx)) {
                count += 1
            }
            idx += 1
        }
        return count
    }

    private static func isASCIIOrUnicodeWhitespace(_ unit: unichar) -> Bool {
        unit == 32 || unit == 9 || unit == 10 || unit == 13 || unit == 0x00A0 || unit == 0x3000
    }
}
