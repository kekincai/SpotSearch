import SwiftUI

/// Visual indexing progress view with current folder display
struct IndexingProgressView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        VStack(spacing: 24) {
            // Animated icon
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.1))
                    .frame(width: 120, height: 120)

                Circle()
                    .stroke(Color.accentColor.opacity(0.3), lineWidth: 4)
                    .frame(width: 100, height: 100)

                Circle()
                    .trim(from: 0, to: appState.indexProgress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.3), value: appState.indexProgress)

                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 40))
                    .foregroundColor(.accentColor)
            }

            // Title
            VStack(spacing: 8) {
                Text("Indexing Files")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("\(appState.indexedFileCount.formatted()) files indexed")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }

            // Current folder indicator
            VStack(spacing: 12) {
                // Animated folder path
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .foregroundColor(.accentColor)

                    Text("Scanning:")
                        .foregroundColor(.secondary)

                    Text(shortenPath(appState.currentScanningPath))
                        .font(.system(.body, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(8)

                // Folder depth visualization
                FolderBreadcrumb(path: appState.currentScanningPath)
            }
            .frame(maxWidth: 500)

            // Progress details
            VStack(spacing: 4) {
                if appState.indexProgress > 0 && appState.indexProgress < 1 {
                    ProgressView(value: appState.indexProgress)
                        .progressViewStyle(.linear)
                        .frame(width: 300)
                }

                Text(appState.statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Tips while waiting
            VStack(spacing: 8) {
                Text("💡 Tip")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)

                Text(randomTip())
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 350)
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func shortenPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private func randomTip() -> String {
        let tips = [
            "Use .pdf to search only PDF files",
            "Type /Documents/ to search within a specific folder",
            "Use ~fuzzy for fzf-style fuzzy matching",
            "Double-click any result to open it",
            "Right-click for more options like 'Reveal in Finder'",
            "SpotSearch automatically updates when files change",
        ]
        return tips.randomElement() ?? tips[0]
    }
}

/// Breadcrumb visualization of folder hierarchy
struct FolderBreadcrumb: View {
    let path: String

    private var components: [String] {
        let home = NSHomeDirectory()
        var displayPath = path
        if path.hasPrefix(home) {
            displayPath = "~" + path.dropFirst(home.count)
        }
        return displayPath.components(separatedBy: "/").filter { !$0.isEmpty }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(components.enumerated()), id: \.offset) { index, component in
                    HStack(spacing: 4) {
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Text(component)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                index == components.count - 1
                                    ? Color.accentColor.opacity(0.2)
                                    : Color(NSColor.controlBackgroundColor)
                            )
                            .cornerRadius(4)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
    }
}

#Preview {
    IndexingProgressView(appState: AppState.shared)
}
