//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import SwiftUI

/// The sidebar: the conversations there were, the pinned ones and then by day, over a search and
/// a button for a new one. The settings are behind the gear at the top.
struct ConversationList: View {
    @Bindable var conversations: Conversations
    /// The conversation open beside this, or nil for a new one.
    let selected: String?
    let onNew: () -> Void
    let onOpen: (Session) -> Void

    @State private var isShowingSettings = false

    private let colors = AIAppearance.shared.tokens.colors
    private let layout = AIAppearance.shared.tokens.layout

    var body: some View {
        VStack(spacing: 0) {
            header
            list
            bottomBar
        }
        .task(id: conversations.searchText) {
            // Waits for typing to pause before searching.
            if !conversations.searchText.isEmpty {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
            }
            await conversations.reload()
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsScreen()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("Chats")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(colors.textPrimary))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body)
                    .foregroundStyle(Color(colors.buttonSecondaryText))
                    .frame(width: layout.buttonHitTargetMinWidth, height: layout.buttonHitTargetMinHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.leading, layout.spacingMd)
        .padding(.trailing, layout.spacingXs)
        // Level with the buttons of the navigation bar beside it.
        .padding(.bottom, layout.spacingSm)
    }

    private var list: some View {
        List {
            ForEach(sections) { section in
                // A row rather than a `Section` header, which would stay over the rows scrolling
                // under it.
                Text(section.id.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(colors.textTertiary))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, layout.spacingMd)
                    .padding(.top, layout.spacingMd)
                    .padding(.bottom, layout.spacingXs)
                    .plainRow()
                ForEach(section.items) { session in
                    row(session)
                }
            }
            if let failure = conversations.failure {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(Color(colors.accentError))
                    .padding(layout.spacingMd)
                    .plainRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable { await conversations.reload() }
    }

    private func row(_ session: Session) -> some View {
        let isSelected = session.id == selected
        return Button {
            onOpen(session)
        } label: {
            Text(session.displayTitle)
                .font(.body)
                .foregroundStyle(Color(colors.textPrimary))
                .lineLimit(1)
                .padding(.horizontal, layout.spacingSm)
                .padding(.vertical, layout.spacingXs)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background(
                    isSelected ? Color(colors.backgroundUtilitySelected) : .clear,
                    in: RoundedRectangle(cornerRadius: layout.radiusLg))
                .padding(.horizontal, layout.spacingXxs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .plainRow()
        .swipeActions {
            Button("Delete", role: .destructive) {
                Task { await conversations.delete(session) }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: layout.spacingXs) {
            HStack(spacing: layout.spacingXs) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color(colors.inputTextIcon))
                    .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
                    .accessibilityHidden(true)
                TextField(
                    "Search conversations", text: $conversations.searchText,
                    prompt: Text("Search").foregroundStyle(Color(colors.inputTextPlaceholder)))
                    .foregroundStyle(Color(colors.inputTextDefault))
                    .submitLabel(.search)
            }
            .font(.body)
            .padding(.horizontal, layout.spacingMd)
            .frame(minHeight: 48)
            .overlay(Capsule().strokeBorder(Color(colors.borderCoreDefault)))

            Button(action: onNew) {
                Image(systemName: "pencil")
                    .font(.body)
                    .foregroundStyle(Color(colors.buttonPrimaryTextOnAccent))
                    .frame(width: layout.buttonVisualHeightMd, height: layout.buttonVisualHeightMd)
                    .background(Color(colors.buttonPrimaryBackground), in: Circle())
                    .frame(width: layout.buttonHitTargetMinWidth, height: layout.buttonHitTargetMinHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New chat")
        }
        .padding(layout.spacingMd)
    }

    private enum Period: CaseIterable {
        case pinned, today, previousWeek, earlier

        /// When the agent last answered, or when the conversation began if it never has, as the
        /// router orders them.
        init(_ session: Session) {
            let date = session.lastResponseAt ?? session.createdAt
            let today = Calendar.current.startOfDay(for: .now)
            let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: today) ?? today
            if session.pinnedAt != nil {
                self = .pinned
            } else if date >= today {
                self = .today
            } else if date >= weekAgo {
                self = .previousWeek
            } else {
                self = .earlier
            }
        }

        var title: String {
            switch self {
            case .pinned: "Pinned"
            case .today: "Today"
            case .previousWeek: "Previous 7 Days"
            case .earlier: "Earlier"
            }
        }
    }

    private struct PeriodSection: Identifiable {
        let id: Period
        let items: [Session]
    }

    /// The conversations by period, each in the router's order. A search comes in order of
    /// relevance, so its days can be in any order.
    private var sections: [PeriodSection] {
        let periods = Dictionary(grouping: conversations.items, by: Period.init)
        return Period.allCases.compactMap { period in
            periods[period].map { PeriodSection(id: period, items: $0) }
        }
    }
}

private extension View {
    /// A list row with nothing of the list's own around it.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
