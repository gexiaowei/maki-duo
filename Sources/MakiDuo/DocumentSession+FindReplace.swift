import AppKit
import Foundation
import MakiDuoCore

extension DocumentSession {
    // MARK: - In-Document Find & Replace (Source, Split & Preview)

    public var findOptions: DocumentSearchOptions {
        DocumentSearchOptions(
            caseSensitive: findCaseSensitive,
            useRegex: findUseRegex,
            wholeWord: findWholeWord
        )
    }

    /// When in Preview-only mode without Replace open, navigation and counts track visible rendered DOM matches.
    public var usesPreviewDOMSearch: Bool {
        viewMode == .previewOnly && !isReplaceBarExpanded
    }

    public var displayedFindMatchCount: Int {
        usesPreviewDOMSearch ? previewFindMatchCount : findMatches.count
    }

    public var displayedActiveFindMatchIndex: Int? {
        usesPreviewDOMSearch ? previewActiveFindMatchIndex : activeFindMatchIndex
    }

    public var activeFindMatch: DocumentSearchMatch? {
        guard let idx = activeFindMatchIndex, idx >= 0, idx < findMatches.count else { return nil }
        return findMatches[idx]
    }

    public func openFindBar(showReplace: Bool) {
        let wasPresented = isFindBarPresented
        if viewMode != .previewOnly {
            let ns = markdownText as NSString
            let loc = max(0, min(selectedRange.location, ns.length))
            let len = max(0, min(selectedRange.length, ns.length - loc))
            if len > 0 && len <= 120 {
                let selected = ns.substring(with: NSRange(location: loc, length: len))
                if !selected.contains("\n") && !selected.contains("\r") {
                    findQuery = selected
                }
            }
        }
        isFindBarPresented = true
        if showReplace {
            isReplaceBarExpanded = true
        } else if !wasPresented {
            isReplaceBarExpanded = false
        }
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: !findQuery.isEmpty)
        findBarFocusToken &+= 1
    }

    public func closeFindBar() {
        guard isFindBarPresented else { return }
        let restoreRange = activeFindMatch?.range
        isFindBarPresented = false
        findMatches = []
        activeFindMatchIndex = nil
        findRegexError = nil
        previewFindMatchCount = 0
        previewActiveFindMatchIndex = nil
        findHighlightRevision &+= 1
        if viewMode != .previewOnly {
            if let restoreRange {
                pendingJumpRange = restoreRange
            }
            editorFocusRestoreToken &+= 1
        }
    }

    public func toggleReplaceBarExpanded() {
        isReplaceBarExpanded.toggle()
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: false)
    }

    public func updateFindQuery(_ newQuery: String) {
        guard newQuery != findQuery else { return }
        findQuery = newQuery
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: !newQuery.isEmpty)
    }

    public func toggleFindCaseSensitive() {
        findCaseSensitive.toggle()
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: true)
    }

    public func toggleFindWholeWord() {
        findWholeWord.toggle()
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: true)
    }

    public func toggleFindUseRegex() {
        findUseRegex.toggle()
        recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: true)
    }

    public func recomputeFindMatches(preferredLocation: Int? = nil, shouldScrollToMatch: Bool = false) {
        guard isFindBarPresented else {
            findMatches = []
            activeFindMatchIndex = nil
            findRegexError = nil
            previewFindMatchCount = 0
            previewActiveFindMatchIndex = nil
            findHighlightRevision &+= 1
            return
        }

        if findQuery.isEmpty {
            findMatches = []
            activeFindMatchIndex = nil
            findRegexError = nil
            previewFindMatchCount = 0
            previewActiveFindMatchIndex = nil
            findHighlightRevision &+= 1
            return
        }

        let result = DocumentSearchEngine.search(query: findQuery, in: markdownText, options: findOptions)
        findMatches = result.matches
        findRegexError = result.errorMessage

        if result.matches.isEmpty {
            activeFindMatchIndex = nil
        } else {
            let anchor = preferredLocation ?? cursorLocation
            activeFindMatchIndex = DocumentSearchEngine.nearestMatchIndex(in: result.matches, fromUTF16Location: anchor)
        }

        if previewFindMatchCount > 0 {
            if let cur = previewActiveFindMatchIndex {
                previewActiveFindMatchIndex = min(cur, previewFindMatchCount - 1)
            } else {
                previewActiveFindMatchIndex = 0
            }
        } else {
            previewActiveFindMatchIndex = nil
        }

        findHighlightRevision &+= 1
        if shouldScrollToMatch {
            findScrollRequestToken &+= 1
        }
    }

    public func findNext() {
        guard !findQuery.isEmpty else {
            openFindBar(showReplace: false)
            return
        }
        if !isFindBarPresented {
            openFindBar(showReplace: false)
            return
        }

        if usesPreviewDOMSearch {
            guard previewFindMatchCount > 0 else { return }
            let current = previewActiveFindMatchIndex ?? -1
            previewActiveFindMatchIndex = (current + 1) % previewFindMatchCount
            findHighlightRevision &+= 1
            findScrollRequestToken &+= 1
            return
        }

        guard !findMatches.isEmpty else { return }
        if let cur = activeFindMatchIndex {
            activeFindMatchIndex = (cur + 1) % findMatches.count
        } else {
            activeFindMatchIndex = 0
        }
        findHighlightRevision &+= 1
        findScrollRequestToken &+= 1
    }

    public func findPrevious() {
        guard !findQuery.isEmpty else {
            openFindBar(showReplace: false)
            return
        }
        if !isFindBarPresented {
            openFindBar(showReplace: false)
            return
        }

        if usesPreviewDOMSearch {
            guard previewFindMatchCount > 0 else { return }
            let current = previewActiveFindMatchIndex ?? 0
            previewActiveFindMatchIndex = (current - 1 + previewFindMatchCount) % previewFindMatchCount
            findHighlightRevision &+= 1
            findScrollRequestToken &+= 1
            return
        }

        guard !findMatches.isEmpty else { return }
        if let cur = activeFindMatchIndex {
            activeFindMatchIndex = (cur - 1 + findMatches.count) % findMatches.count
        } else {
            activeFindMatchIndex = findMatches.count - 1
        }
        findHighlightRevision &+= 1
        findScrollRequestToken &+= 1
    }

    public func updatePreviewFindState(total: Int, activeIndex: Int?, error: String?) {
        previewFindMatchCount = max(0, total)
        if total > 0 {
            if let activeIndex, activeIndex >= 0, activeIndex < total {
                previewActiveFindMatchIndex = activeIndex
            } else {
                previewActiveFindMatchIndex = 0
            }
        } else {
            previewActiveFindMatchIndex = nil
        }
        if usesPreviewDOMSearch, let error, !error.isEmpty {
            findRegexError = error
        }
    }

    public func replaceCurrentFindMatch() {
        guard isFindBarPresented, !findQuery.isEmpty, findRegexError == nil else { return }
        if findMatches.isEmpty {
            recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: false)
        }
        guard !findMatches.isEmpty else { return }
        let idx = activeFindMatchIndex ?? 0
        let safeIdx = max(0, min(idx, findMatches.count - 1))
        let targetMatch = findMatches[safeIdx]

        guard let rep = DocumentSearchEngine.replaceMatch(
            in: markdownText,
            matchRange: targetMatch.range,
            query: findQuery,
            replacement: replaceText,
            options: findOptions
        ) else { return }

        pendingFindLocationAfterEdit = rep.replaceRange.location + (rep.replacementText as NSString).length
        pendingFindScrollAfterEdit = true
        applyProgrammaticReplacement(rep)
    }

    public func replaceAllFindMatches() {
        guard isFindBarPresented, !findQuery.isEmpty, findRegexError == nil else { return }
        guard let res = DocumentSearchEngine.replaceAll(
            in: markdownText,
            query: findQuery,
            replacement: replaceText,
            options: findOptions
        ) else {
            showToast(L10n.tr("toast.replace_no_match"))
            return
        }
        pendingFindLocationAfterEdit = res.replacement.newSelectedRange.location
        pendingFindScrollAfterEdit = false
        applyProgrammaticReplacement(res.replacement)
        showToast(L10n.tr("toast.replace_all_done", res.count))
    }
}
