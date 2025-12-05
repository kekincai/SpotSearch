# SpotSearch

<p align="center">
  <img src="SpotSearch/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="SpotSearch Icon">
</p>

<p align="center">
  <strong>⚡ Blazing-fast file search for macOS</strong>
</p>

<p align="center">
  A macOS native file search application inspired by Windows "Everything".<br>
  Real-time file monitoring • Instant search • Beautiful UI
</p>

---

## ✨ Features

### 🔍 Lightning Fast Search
- **Prefix matching** - Type to instantly find files starting with your query
- **Extension filter** - Search `.pdf`, `.png`, `.swift` etc.
- **Path search** - Find files in specific directories with `/path/`
- **Fuzzy matching** - fzf-style fuzzy search with `~query`
- **Full-text search** - Powered by SQLite FTS5

### 📁 Smart File Indexing
- **First-run setup** - Choose which folders to index
- **Real-time monitoring** - FSEvents keeps your index up-to-date
- **Progress visualization** - See exactly which folder is being scanned
- **Efficient storage** - SQLite with WAL mode for fast concurrent access

### 🎨 Native macOS Experience
- **SwiftUI interface** - Modern, responsive design
- **NSTableView performance** - Handles millions of files smoothly
- **Context menu** - Open, Reveal in Finder, Copy Path
- **Dark mode support** - Follows system appearance

---

## 🚀 Getting Started

### Requirements
- macOS 13.0 (Ventura) or later
- Xcode 15.0 or later

### Build & Run

```bash
# Clone the repository
git clone https://github.com/yourusername/SpotSearch.git
cd SpotSearch

# Open in Xcode
open SpotSearch.xcodeproj

# Or build from command line
xcodebuild -project SpotSearch.xcodeproj -scheme SpotSearch -configuration Debug build
```

### First Launch
1. The app will show a **Welcome** screen
2. Select folders you want to index (e.g., ~/Documents, ~/Downloads)
3. Click **"Start Indexing"** to begin
4. Once complete, start searching!

---

## 🔎 Search Syntax

| Pattern | Description | Example |
|---------|-------------|---------|
| `text` | Prefix match on filename | `app` → Application.app |
| `.ext` | Filter by extension | `.pdf` → all PDFs |
| `/path/` | Search in path | `/Documents/` → files in Documents |
| `~query` | Fuzzy match | `~spsr` → SpotSearch |
| `*text*` | Contains substring | `*test*` → files containing "test" |

---

## 🏗️ Architecture

```
SpotSearch/
├── Models/
│   └── FileInfo.swift          # File data model
├── Database/
│   └── FileDatabase.swift      # SQLite + FTS5 storage
├── Scanner/
│   └── FileScanner.swift       # Directory traversal
├── Monitor/
│   └── FSEventsMonitor.swift   # Real-time file watching
├── Search/
│   ├── TrieNode.swift          # Prefix tree index
│   ├── InvertedIndex.swift     # Path token index
│   ├── FuzzyMatcher.swift      # fzf-style matching
│   └── SearchEngine.swift      # Unified search API
└── Views/
    ├── ContentView.swift       # Main window
    ├── WelcomeView.swift       # First-run setup
    ├── IndexingProgressView.swift
    ├── FileResultsTable.swift  # NSTableView wrapper
    └── SettingsView.swift      # Preferences
```

---

## ⚙️ Settings

Access settings via the **⚙️ gear icon** in the toolbar:

- **Monitored Directories** - Add/remove indexed folders
- **Launch at Login** - Start automatically on login (macOS 13+)
- **Show Hidden Files** - Include dotfiles in search
- **Rebuild Index** - Force a complete re-scan

---

## 🔒 Permissions

SpotSearch requires **Full Disk Access** to index all your files:

1. Open **System Settings** → **Privacy & Security** → **Full Disk Access**
2. Click the **+** button
3. Add **SpotSearch.app**

---

## 📄 License

MIT License - feel free to use and modify!

---

## 🙏 Acknowledgments

- Inspired by [Everything](https://www.voidtools.com/) for Windows
- Built with Swift, SwiftUI, and SQLite
- Icons generated with AI assistance

---

<p align="center">
  Made with ❤️ for macOS
</p>
