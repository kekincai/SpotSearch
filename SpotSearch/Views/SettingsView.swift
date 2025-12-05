import ServiceManagement
import SwiftUI

/// Settings view for configuring the application
struct SettingsView: View {
    @StateObject private var appState = AppState.shared
    @Environment(\.dismiss) private var dismiss

    @State private var newDirectory: String = ""
    @State private var showDirectoryPicker = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    appState.saveSettings()
                    dismiss()
                }
                .keyboardShortcut(.return)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Monitored Directories
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Monitored Directories")
                                .font(.headline)

                            Text("SpotSearch will index and monitor these directories for changes.")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            ForEach(appState.monitoredDirectories, id: \.self) { directory in
                                HStack {
                                    Image(systemName: "folder.fill")
                                        .foregroundColor(.accentColor)
                                    Text(directory)
                                        .lineLimit(1)
                                    Spacer()
                                    Button(action: {
                                        appState.monitoredDirectories.removeAll { $0 == directory }
                                    }) {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundColor(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 4)
                            }

                            Button(action: { showDirectoryPicker = true }) {
                                Label("Add Directory", systemImage: "plus.circle.fill")
                            }
                        }
                        .padding()
                    }

                    // General Settings
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("General")
                                .font(.headline)

                            Toggle("Launch at Login", isOn: $appState.launchAtLogin)
                                .onChange(of: appState.launchAtLogin) { newValue in
                                    setLaunchAtLogin(enabled: newValue)
                                }

                            Toggle("Show Hidden Files", isOn: $appState.showHiddenFiles)
                        }
                        .padding()
                    }

                    // Index Management
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Index Management")
                                .font(.headline)

                            HStack {
                                VStack(alignment: .leading) {
                                    Text("\(appState.indexedFileCount.formatted()) files indexed")
                                    if appState.isIndexing {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                    }
                                }

                                Spacer()

                                Button("Rebuild Index") {
                                    Task { await appState.rebuildIndex() }
                                }
                                .disabled(appState.isIndexing)
                            }

                            Button(role: .destructive) {
                                appState.database.clearAll()
                                appState.indexedFileCount = 0
                            } label: {
                                Text("Clear Index")
                            }
                        }
                        .padding()
                    }

                    // About
                    GroupBox {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("About SpotSearch")
                                .font(.headline)
                            Text("Version 1.0.0")
                                .foregroundColor(.secondary)
                            Text("A blazing-fast file search for macOS")
                                .foregroundColor(.secondary)
                        }
                        .padding()
                    }
                }
                .padding()
            }
        }
        .frame(width: 500, height: 600)
        .fileImporter(
            isPresented: $showDirectoryPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let path = url.path
                if !appState.monitoredDirectories.contains(path) {
                    appState.monitoredDirectories.append(path)
                }
            }
        }
    }

    private func setLaunchAtLogin(enabled: Bool) {
        #if os(macOS)
            if #available(macOS 13.0, *) {
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    print("Failed to set launch at login: \(error)")
                }
            }
        #endif
    }
}

#Preview {
    SettingsView()
}
