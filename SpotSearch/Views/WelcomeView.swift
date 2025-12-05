import SwiftUI
import UniformTypeIdentifiers

/// Welcome view for first-time setup
struct WelcomeView: View {
    @ObservedObject var appState: AppState
    @State private var selectedDirectories: [String] = []
    @State private var showDirectoryPicker = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 16) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(
                        .linearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Text("Welcome to SpotSearch")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Text("Blazing-fast file search for macOS")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 40)
            .padding(.bottom, 32)

            Divider()

            // Directory selection
            VStack(alignment: .leading, spacing: 16) {
                Text("Select folders to index")
                    .font(.headline)

                Text("SpotSearch will scan these folders and keep them indexed for instant search.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // Selected directories list
                ScrollView {
                    VStack(spacing: 8) {
                        if selectedDirectories.isEmpty {
                            HStack {
                                Image(systemName: "folder.badge.questionmark")
                                    .font(.system(size: 32))
                                    .foregroundColor(.secondary)
                                VStack(alignment: .leading) {
                                    Text("No folders selected")
                                        .font(.headline)
                                    Text("Click 'Add Folder' or quick-add buttons below")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding()
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(8)
                        } else {
                            ForEach(selectedDirectories, id: \.self) { directory in
                                DirectoryRow(
                                    path: directory,
                                    onRemove: {
                                        selectedDirectories.removeAll { $0 == directory }
                                    }
                                )
                            }
                        }
                    }
                }
                .frame(height: 180)

                // Add folder buttons
                HStack {
                    Button(action: { showDirectoryPicker = true }) {
                        Label("Add Folder", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    // Quick add buttons
                    Button("~/Documents") {
                        addDirectory(NSHomeDirectory() + "/Documents")
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)

                    Button("~/Downloads") {
                        addDirectory(NSHomeDirectory() + "/Downloads")
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)

                    Button("Home (~)") {
                        addDirectory(NSHomeDirectory())
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                }
            }
            .padding(24)

            Spacer()

            Divider()

            // Start button - VERY PROMINENT
            VStack(spacing: 12) {
                // Big start button
                Button(action: startIndexing) {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("Start Indexing")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(selectedDirectories.isEmpty)

                if selectedDirectories.isEmpty {
                    Text("👆 Please select at least one folder above")
                        .font(.caption)
                        .foregroundColor(.orange)
                } else {
                    Text("Ready to index \(selectedDirectories.count) folder(s)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color(NSColor.controlBackgroundColor))
        }
        .frame(width: 600, height: 580)
        .fileImporter(
            isPresented: $showDirectoryPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls {
                    addDirectory(url.path)
                }
            }
        }
    }

    private func addDirectory(_ path: String) {
        guard !selectedDirectories.contains(path) else { return }
        guard FileManager.default.fileExists(atPath: path) else { return }
        selectedDirectories.append(path)
    }

    private func startIndexing() {
        print("[WelcomeView] startIndexing called with \(selectedDirectories.count) directories")
        print("[WelcomeView] Directories: \(selectedDirectories)")

        // Save directories first
        appState.monitoredDirectories = selectedDirectories
        appState.saveSettings()

        print("[WelcomeView] Setting isIndexing = true")

        // Set isIndexing immediately to trigger UI transition
        appState.isIndexing = true
        appState.statusMessage = "Preparing to scan..."

        print("[WelcomeView] isIndexing is now: \(appState.isIndexing)")

        // Start indexing in background
        Task {
            print("[WelcomeView] Task started, calling appState.startIndexing()")
            await appState.startIndexing()
            print("[WelcomeView] appState.startIndexing() completed")
        }
    }
}

/// Row showing a selected directory
struct DirectoryRow: View {
    let path: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 24))
                .foregroundColor(.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text((path as NSString).lastPathComponent)
                    .font(.headline)
                Text(path)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            // Estimated size
            if let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64 {
                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
    }
}

#Preview {
    WelcomeView(appState: AppState.shared)
}
