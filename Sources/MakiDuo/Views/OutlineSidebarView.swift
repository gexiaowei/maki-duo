import Combine
import MakiDuoCore
import Observation
import SwiftUI

/// Lifecycle holder bridging `@StateObject` ownership with `@Observable` models (avoids macOS 27 CLT missing `libSwiftUIMacros.dylib`)
@MainActor
public final class ObservableHolder<Value>: ObservableObject {
    public let value: Value
    public init(_ makeValue: () -> Value) {
        self.value = makeValue()
    }
}

@Observable
@MainActor
final class OutlineViewLocalState {
    var filterText: String = ""
    var collapsedSectionIDs: Set<String> = []
}

public struct OutlineSidebarView: View {
    public var session: DocumentSession
    @StateObject private var localHolder = ObservableHolder { OutlineViewLocalState() }

    public init(session: DocumentSession) {
        self.session = session
    }

    private var local: OutlineViewLocalState { localHolder.value }

    private var filteredItems: [OutlineItem] {
        let items = session.analysis.outline
        let q = local.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            var result: [OutlineItem] = []
            var collapsedBelowLevel: Int? = nil
            for item in items {
                if let cLevel = collapsedBelowLevel {
                    if item.level > cLevel {
                        continue
                    } else {
                        collapsedBelowLevel = nil
                    }
                }
                result.append(item)
                if item.level <= 2 && local.collapsedSectionIDs.contains(item.id) {
                    collapsedBelowLevel = item.level
                }
            }
            return result
        }
        return items.filter { $0.title.lowercased().contains(q) }
    }

    private func hasChildren(_ item: OutlineItem) -> Bool {
        guard item.level <= 2,
              let idx = session.analysis.outline.firstIndex(of: item),
              idx + 1 < session.analysis.outline.count else { return false }
        return session.analysis.outline[idx + 1].level > item.level
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField("过滤大纲", text: $bindableLocal.filterText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                if !local.filterText.isEmpty {
                    Button {
                        local.filterText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.top, 8)

            HStack(spacing: 6) {
                MakiIconImage(.navSidebar, size: 14)
                Text("大纲")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(session.analysis.outline.count) 节")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            if session.analysis.outline.isEmpty {
                VStack(spacing: 8) {
                    MakiIconImage(.navSidebar, size: 26)
                        .opacity(0.75)
                    Text("使用 # 标题组织章节")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(filteredItems) { item in
                                outlineRow(for: item)
                                    .id(item.id)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 14)
                    }
                    .onChange(of: session.activeOutlineID) { _, newID in
                        if let newID {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                proxy.scrollTo(newID, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .frame(minWidth: 185, idealWidth: 215, maxWidth: 280)
    }

    @ViewBuilder
    private func outlineRow(for item: OutlineItem) -> some View {
        let isSelected = (session.activeOutlineID == item.id)
        let indentLevel = min(2, max(0, item.level - 1))
        HStack(spacing: 5) {
            if local.filterText.isEmpty && hasChildren(item) {
                Button {
                    if local.collapsedSectionIDs.contains(item.id) {
                        local.collapsedSectionIDs.remove(item.id)
                    } else {
                        local.collapsedSectionIDs.insert(item.id)
                    }
                } label: {
                    Image(systemName: local.collapsedSectionIDs.contains(item.id) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 12)
            }

            Text(item.title)
                .font(.system(
                    size: item.level == 1 ? 12.5 : 12,
                    weight: isSelected ? .semibold : (item.level == 1 ? .medium : .regular)
                ))
                .foregroundStyle(isSelected ? Color.accentColor : (item.level <= 2 ? Color.primary : Color.secondary))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(indentLevel) * 12 + 6)
        .padding(.trailing, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            session.jumpToOutlineItem(item)
        }
    }
}
