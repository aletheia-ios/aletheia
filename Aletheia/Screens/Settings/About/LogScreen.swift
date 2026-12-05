//
//  LogScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LogScreen: View {
    @Environment(\.dimensions) private var dimensions
    @State private var vm = LogViewModel()
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var selected: AppLog.Entry?
    @State private var filtering = false
    @State private var clearing = false
    @State private var reload = 0

    private enum Layout {
        static let skeletonRows = 10
    }

    var body: some View {
        @Bindable var vm = vm
        let visible = vm.visible
        let phase = vm.phase

        VStack(spacing: 0) {
            if vm.storageFailure != nil {
                Banner(
                    "Some logs couldn't be saved",
                    message: "The full history can't be exported",
                    systemImage: "exclamationmark.triangle"
                )
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space8)
            }
            switch phase {
            case .pending:
                Skeleton.transition(.opacity)
            case .failed:
                UnavailableView("Couldn't Read Logs", systemImage: "exclamationmark.triangle") {
                    Text(vm.loadFailure?.sentence ?? "Try reading the logs again.")
                } actions: {
                    Button("Try Again") { reload += 1 }
                }
                .transition(.opacity)
            case .empty:
                Group {
                    if vm.filtering {
                        UnavailableView("No Matching Logs", systemImage: "text.alignleft") {
                            Text("Change your search or filters to see more entries.")
                        } actions: {
                            Button("Clear Filters", action: vm.clearFilters)
                        }
                    } else {
                        UnavailableView("No Logs Yet", systemImage: "text.alignleft") {
                            Text("Nothing logged yet.")
                        }
                    }
                }
                .transition(.opacity)
            case .content:
                Console.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.canvas)
        .overlay(alignment: .bottom) {
            if !vm.following && phase == .content {
                Resume.transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .animation(.settle, value: vm.following)
        .safeAreaInset(edge: .top, spacing: 0) {
            if vm.filterCount > 0 { Filters }
        }
        .navigationTitle("Logs")
        .navigationSubtitle(Subtitle(visible: visible.count))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $vm.query, placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search logs"
        )
        .toolbar { Toolbar }
        .task(id: reload) { await vm.observe() }
        .onChange(of: visible.last?.id) { _, _ in
            if vm.following { position.scrollTo(edge: .bottom) }
        }
        .onChange(of: vm.following) { _, following in
            if following { position.scrollTo(edge: .bottom) }
        }
        .onChange(of: vm.query) { _, query in
            if !query.isEmpty { vm.pause() }
        }
        .sheet(isPresented: $filtering) { LogFilters(vm: vm) }
        .sheet(item: $selected) { LogEntryInspector(entry: $0) }
        .alert("Clear Logs?", isPresented: $clearing) {
            Button("Clear Logs", role: .destructive) {
                Task {
                    await vm.clear()
                    reload += 1
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes all saved logs, including older entries. It can't be undone.")
        }
        .alert(vm.actionFailure?.title ?? "Couldn't Update Logs", isPresented: $vm.showingFailure) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(vm.actionFailure?.message ?? "Try again.")
        }
        .fileExporter(
            isPresented: $vm.exporting, document: vm.exportDocument,
            contentType: .plainText, defaultFilename: vm.exportName
        ) { vm.exported($0) }
    }

    // MARK: Filters

    private var Filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: dimensions.spacing.space8) {
                if vm.levels != Set(LogViewModel.availableLevels) {
                    if vm.levels.isEmpty {
                        FilterChip("No Levels") { vm.levels = Set(LogViewModel.availableLevels) }
                    } else {
                        ForEach(
                            LogViewModel.availableLevels.filter { vm.levels.contains($0) },
                            id: \.self
                        ) { level in
                            FilterChip(level.rawValue.capitalized) { vm.removeFilter(level) }
                        }
                    }
                }
                if let category = vm.category {
                    FilterChip(category.rawValue.capitalized) { vm.category = nil }
                }
                Button("Clear Filters", action: vm.clearFilters)
                    .font(.caption)
                    .frame(minHeight: dimensions.touchTarget)
            }
            .padding(.horizontal, dimensions.screenMargin)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    private func FilterChip(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: dimensions.spacing.space8) {
                Text(title)
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .foregroundStyle(.brandText)
            .background(.brandSubtle, in: .capsule)
            .frame(minHeight: dimensions.touchTarget)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Remove \(title) filter")
    }

    // MARK: Lines

    private var Console: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if vm.entries.count >= AppLog.screenLimit {
                    Text("Showing the latest \(AppLog.screenLimit.formatted()) entries")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(dimensions.spacing.space12)
                }
                ForEach(vm.visible) { entry in
                    Button {
                        vm.pause()
                        selected = entry
                    } label: {
                        LogConsoleRow(entry: entry)
                    }
                    .buttonStyle(PressableButtonStyle(pressedScale: 1))
                    .contextMenu {
                        Button("Copy Entry", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = entry.line
                        }
                        Button("Show Details", systemImage: "info.circle") {
                            vm.pause()
                            selected = entry
                        }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(vm.following ? .bottom : .top, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { vm.pause() }
        }
    }

    private func Subtitle(visible: Int) -> Text {
        let total = vm.entries.count
        if visible < total { return Text("\(visible) of \(total) shown") }
        return vm.following ? Text("Live") : Text("Paused")
    }

    private var Resume: some View {
        Button(action: vm.resume) {
            HStack(spacing: dimensions.spacing.space8) {
                Image(systemName: "arrow.down")
                if vm.pendingCount >= AppLog.screenLimit {
                    Text("\(AppLog.screenLimit.formatted())+ New Entries")
                } else if vm.pendingCount > 0 {
                    Text("^[\(vm.pendingCount) New Entry](inflect: true)")
                } else {
                    Text("Jump to Latest")
                }
            }
            .font(.subheadline.weight(.semibold))
            .contentTransition(.numericText())
            .padding(.horizontal, dimensions.spacing.space16)
            .frame(minHeight: dimensions.touchTarget)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .padding(.bottom, dimensions.spacing.space12)
        .accessibilityHint("Resumes live logs")
    }

    private var Skeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                HStack(spacing: dimensions.spacing.space12) {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                        .frame(width: dimensions.spacing.space64)
                    RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                }
                .frame(height: dimensions.spacing.space12)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.quaternary)
        .padding(dimensions.screenMargin)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ToolbarContentBuilder
    private var Toolbar: some ToolbarContent {
        let loaded = vm.loaded
        let busy = vm.busy
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                filtering = true
            } label: {
                if vm.filterCount > 0 {
                    Label("\(vm.filterCount)", systemImage: "line.3.horizontal.decrease")
                        .labelStyle(.titleAndIcon)
                } else {
                    Label("Filter Logs", systemImage: "line.3.horizontal.decrease")
                }
            }
            .tint(vm.filterCount > 0 ? .brand : .primary)
            .accessibilityLabel("Filter logs, \(vm.filterCount) active filters")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Export Visible Entries", systemImage: "line.3.horizontal.decrease") {
                    Task { await vm.prepareExport(visibleOnly: true) }
                }
                .disabled(vm.visible.isEmpty || busy)
                Button("Export All History", systemImage: "square.and.arrow.up") {
                    Task { await vm.prepareExport() }
                }
                .disabled(!loaded || vm.entries.isEmpty || vm.storageFailure != nil || busy)
                Divider()
                Button("Clear Logs", systemImage: "trash", role: .destructive) { clearing = true }
                    .disabled(busy || (!loaded && vm.loadFailure == nil))
            } label: {
                if busy {
                    Spinner()
                } else {
                    Label("Log Actions", systemImage: "ellipsis")
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .disabled(busy)
        }
    }
}

private struct LogConsoleRow: View {
    let entry: AppLog.Entry
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var timeWidth = Dimensions.Spacing.space64

    private enum Layout {
        static let maxLines = 2
    }

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: dimensions.spacing.space4))
            : AnyLayout(
                HStackLayout(alignment: .firstTextBaseline, spacing: dimensions.spacing.space12))
        let category = Text(entry.category.rawValue).fontWeight(.semibold).foregroundStyle(
            .secondary)
        let marker =
            entry.level.glyph.map {
                Text("\(Image(systemName: $0)) ").foregroundStyle(entry.level.ink)
            } ?? Text(verbatim: "")

        VStack(spacing: 0) {
            layout {
                Text(
                    entry.date,
                    format: .verbatim(
                        "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
                        locale: Locale(identifier: "en_US_POSIX"), timeZone: .current,
                        calendar: .current)
                )
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: typeSize.isAccessibilitySize ? nil : timeWidth, alignment: .leading)
                Text("\(marker)\(category)  \(entry.message)")
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : Layout.maxLines)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space12)
            Divider().padding(.leading, dimensions.screenMargin)
        }
        .background {
            if entry.level == .error { Palette.dangerSubtle }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.level.rawValue), \(entry.category.rawValue), \(entry.message)")
        .accessibilityValue(Text(entry.date, format: .dateTime.hour().minute().second()))
        .accessibilityHint("Shows entry details and copy options")
    }
}

private struct LogFilters: View {
    @Bindable var vm: LogViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let levels = vm.levels
        let category = vm.category
        NavigationStack {
            Form {
                Section {
                    ForEach(LogViewModel.availableLevels, id: \.self) { level in
                        Button {
                            vm.toggle(level)
                        } label: {
                            HStack {
                                Image(
                                    systemName: levels.contains(level)
                                        ? "checkmark.circle.fill" : "circle"
                                )
                                .foregroundStyle(levels.contains(level) ? Color.brand : .secondary)
                                Label(level.rawValue.capitalized, systemImage: level.symbol)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(vm.count(level).formatted())
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(levels.contains(level) ? .isSelected : [])
                    }
                } header: {
                    Text("Level")
                } footer: {
                    Text("Multiple OK. Counts follow the search and subsystem filter.")
                }
                Section("Subsystem") {
                    Category(nil, selected: category == nil)
                    ForEach(vm.categories, id: \.self) { item in
                        Category(item, selected: category == item)
                    }
                }
            }
            .navigationTitle("Filter Logs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear Filters", action: vm.clearFilters)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .containerBackground(.clear, for: .navigation)
        }
        .presentationDetents([.medium, .large])
    }

    private func Category(_ category: AppLog.Category?, selected: Bool) -> some View {
        Button {
            vm.category = category
        } label: {
            HStack {
                Text(category?.rawValue.capitalized ?? "All Subsystems")
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.brand) }
            }
            .foregroundStyle(.primary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LogEntryInspector: View {
    let entry: AppLog.Entry
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(entry.message)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                Section {
                    LabeledContent("Level") {
                        Text(
                            "\(Image(systemName: entry.level.symbol)) \(entry.level.rawValue.capitalized)"
                        )
                        .foregroundStyle(entry.level.ink)
                    }
                    LabeledContent("Subsystem", value: entry.category.rawValue)
                    LabeledContent("Time") {
                        Text(
                            entry.date,
                            format: .dateTime.day().month().year().hour().minute().second()
                                .timeZone(.specificName(.short)))
                    }
                    LabeledContent("UTC") {
                        Text(
                            entry.date.formatted(
                                Date.ISO8601FormatStyle(includingFractionalSeconds: true))
                        )
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("Log Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(
                        copied ? "Copied" : "Copy Entry",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    ) {
                        UIPasteboard.general.string = entry.line
                        copied = true
                    }
                    .labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .containerBackground(.clear, for: .navigation)
        }
        .presentationDetents([.medium, .large])
    }
}

extension AppLog.Level {
    fileprivate var ink: Color {
        switch self {
        case .error: .dangerText
        case .warning: .warningText
        default: .secondary
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .error: "xmark.octagon"
        case .warning: "exclamationmark.triangle"
        default: "info.circle"
        }
    }

    fileprivate var glyph: String? {
        switch self {
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        default: nil
        }
    }
}
