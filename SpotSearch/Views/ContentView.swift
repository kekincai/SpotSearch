import SwiftUI

/// Main content view with search bar and results
struct ContentView: View {
    @StateObject private var appState = AppState.shared
    @StateObject private var searchEngine = AppState.shared.searchEngine
    @State private var selectedFileId: Int64?
    @State private var showSettings = false

    var body: some View {
        Group {
            // Show different views based on app state
            if !appState.hasCompletedOnboarding && !appState.isIndexing {
                // First run: show welcome/setup view
                WelcomeView(appState: appState)
            } else if appState.isIndexing {
                // Indexing in progress: show progress view
                IndexingProgressView(appState: appState)
                    .frame(minWidth: 600, minHeight: 500)
            } else {
                // Normal operation: show search view
                mainSearchView
            }
        }
    }

    /// Main search interface
    private var mainSearchView: some View {
        VStack(spacing: 0) {
            // Search bar
            SearchBarView(query: $appState.searchQuery)
                .onChange(of: appState.searchQuery) { newValue in
                    searchEngine.search(newValue)
                }

            Divider()

            // Results
            if searchEngine.isSearching {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.searchQuery.isEmpty {
                EmptyStateView(appState: appState)
            } else if searchEngine.results.isEmpty {
                NoResultsView(query: appState.searchQuery)
            } else {
                FileResultsTableView(
                    files: searchEngine.results,
                    selectedFileId: $selectedFileId
                )
            }

            // Status bar
            StatusBarView(appState: appState, resultCount: searchEngine.resultCount)
        }
        .frame(minWidth: 700, minHeight: 500)
        .background(Color(NSColor.windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { showSettings = true }) {
                    Image(systemName: "gear")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button(action: {
                    Task { await appState.rebuildIndex() }
                }) {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(appState.isIndexing)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }
}

// MARK: - Search Bar

struct SearchBarView: View {
    @Binding var query: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 16, weight: .medium))

            TextField("Search files...", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .focused($isFocused)
                .onSubmit {
                    // Open first result on Enter
                }

            if !query.isEmpty {
                Button(action: { query = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(NSColor.controlBackgroundColor))
        .onAppear {
            isFocused = true
        }
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        VStack(spacing: 16) {
            if appState.isIndexing {
                ProgressView()
                    .scaleEffect(1.5)
                Text("Indexing files...")
                    .font(.headline)
                Text("\(appState.indexedFileCount.formatted()) files scanned")
                    .foregroundColor(.secondary)
            } else {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 64))
                    .foregroundColor(.secondary)
                Text("Start typing to search")
                    .font(.headline)
                Text("Search by filename, extension (.pdf), or path (/Documents/)")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 8) {
                    HelpItem(prefix: "prefix", description: "Match filenames starting with...")
                    HelpItem(prefix: ".ext", description: "Filter by extension")
                    HelpItem(prefix: "/path/", description: "Search in path")
                    HelpItem(prefix: "~fuzzy", description: "Fuzzy search")
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct HelpItem: View {
    let prefix: String
    let description: String

    var body: some View {
        HStack(spacing: 8) {
            Text(prefix)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.accentColor)
                .frame(width: 80, alignment: .trailing)
            Text(description)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - No Results

struct NoResultsView: View {
    let query: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No results for \"\(query)\"")
                .font(.headline)
            Text("Try a different search term")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Status Bar

struct StatusBarView: View {
    @ObservedObject var appState: AppState
    let resultCount: Int

    var body: some View {
        HStack {
            Text(appState.statusMessage)
                .foregroundColor(.secondary)
                .font(.caption)

            Spacer()

            if resultCount > 0 {
                Text("\(resultCount) results")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }

            Text("\(appState.indexedFileCount.formatted()) files indexed")
                .foregroundColor(.secondary)
                .font(.caption)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

#Preview {
    ContentView()
}
