#if os(macOS)
import AppKit
import SwiftUI

/// Tools > Browse File History…: the saved versions of the current file.
struct FileHistoryView: View {
    let fileURL: URL
    let canRestore: Bool
    let onCompare: (FileHistoryStore.Snapshot) -> Void
    let onRestore: (FileHistoryStore.Snapshot) -> Void
    let onOpenAsTab: (FileHistoryStore.Snapshot) -> Void
    let onClose: () -> Void

    @State private var snapshots: [FileHistoryStore.Snapshot] = []
    @State private var selection: FileHistoryStore.Snapshot.ID?
    @State private var confirmClear = false
    @AppStorage(FileHistoryStore.enabledDefaultsKey) private var keepsHistory = true

    private var selected: FileHistoryStore.Snapshot? {
        snapshots.first { $0.id == selection }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("File History")
                    .font(.headline)
                Text(fileURL.lastPathComponent)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if snapshots.isEmpty {
                ContentUnavailableView(
                    "No Earlier Versions",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("A copy of this file is kept each time you save it.")
                )
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                List(snapshots, selection: $selection) { snapshot in
                    HStack {
                        Text(snapshot.date, format: .dateTime.day().month().year().hour().minute().second())
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.byteCount), countStyle: .file))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .contextMenu {
                        Button("Compare with Current") { onCompare(snapshot) }
                        Button("Open in New Tab") { onOpenAsTab(snapshot) }
                        Button("Restore This Version") { onRestore(snapshot) }
                            .disabled(!canRestore)
                    }
                }
                .frame(minHeight: 220)
                .accessibilityLabel("Saved versions")
                .onKeyPress(.return) {
                    guard let selected else { return .ignored }
                    onCompare(selected)
                    return .handled
                }
            }

            Toggle("Keep a copy of files each time they are saved", isOn: $keepsHistory)
                .font(.callout)

            HStack {
                Button("Clear History…", role: .destructive) { confirmClear = true }
                    .disabled(snapshots.isEmpty)
                Spacer()
                Button("Open in New Tab") { selected.map(onOpenAsTab) }
                    .disabled(selected == nil)
                Button("Restore") { selected.map(onRestore) }
                    .disabled(selected == nil || !canRestore)
                    .help("Replaces the editor text with this version. Save to keep it.")
                Button("Compare") { selected.map(onCompare) }
                    .disabled(selected == nil)
                    .keyboardShortcut(.defaultAction)
                Button("Done", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560)
        .task { reload() }
        .confirmationDialog(
            "Delete the saved versions of \(fileURL.lastPathComponent)?",
            isPresented: $confirmClear
        ) {
            Button("Delete Versions", role: .destructive) {
                try? FileHistoryStore.standard.removeHistory(for: fileURL)
                reload()
            }
        } message: {
            Text("The file itself is not changed.")
        }
    }

    private func reload() {
        snapshots = FileHistoryStore.standard.snapshots(for: fileURL)
        if selection == nil || !snapshots.contains(where: { $0.id == selection }) {
            selection = snapshots.first?.id
        }
    }
}

extension ContentView {
    var fileHistorySheet: some View {
        let tab = viewModel.selectedTab
        return Group {
            if let tab, let url = tab.fileURL {
                FileHistoryView(
                    fileURL: url,
                    canRestore: !tab.isReadOnlyPreview && !tab.usesFileBackedStorage && !tab.isLoadingContent,
                    onCompare: { snapshot in
                        showFileHistory = false
                        compareCurrentTab(with: snapshot, fileName: url.lastPathComponent)
                    },
                    onRestore: { snapshot in
                        guard let text = try? FileHistoryStore.standard.content(of: snapshot) else { return }
                        showFileHistory = false
                        editorExternalMutationRevision &+= 1
                        currentContentBinding.wrappedValue = text
                        findStatusMessage = String(localized: "Restored an earlier version. Save to keep it.")
                    },
                    onOpenAsTab: { snapshot in
                        guard let text = try? FileHistoryStore.standard.content(of: snapshot) else { return }
                        showFileHistory = false
                        viewModel.openUntitledTab(content: text)
                    },
                    onClose: { showFileHistory = false }
                )
            } else {
                VStack(spacing: 12) {
                    Text("File history is available for saved files.")
                    Button("Done") { showFileHistory = false }.keyboardShortcut(.cancelAction)
                }
                .padding(24)
            }
        }
    }

    func compareCurrentTab(with snapshot: FileHistoryStore.Snapshot, fileName: String) {
        guard let current = viewModel.selectedTab?.document.string(),
              let earlier = try? FileHistoryStore.standard.content(of: snapshot) else { return }
        let date = snapshot.date.formatted(date: .abbreviated, time: .shortened)
        let comparison = EditorViewModel.DocumentComparisonSnapshot(
            title: fileName,
            leftTitle: String(localized: "Saved \(date)"),
            rightTitle: String(localized: "Current"),
            leftContent: earlier,
            rightContent: current
        )
        Task { await presentDocumentDiff(comparison) }
    }
}
#endif
