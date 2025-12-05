import AppKit
import SwiftUI

/// High-performance file results table using NSTableView
struct FileResultsTableView: NSViewRepresentable {
    let files: [FileInfo]
    @Binding var selectedFileId: Int64?

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let tableView = NSTableView()
        tableView.style = .inset
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = false
        tableView.rowHeight = 28
        tableView.intercellSpacing = NSSize(width: 10, height: 2)

        // Columns
        let iconColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("icon"))
        iconColumn.title = ""
        iconColumn.width = 24
        iconColumn.minWidth = 24
        iconColumn.maxWidth = 24
        tableView.addTableColumn(iconColumn)

        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "Name"
        nameColumn.width = 250
        nameColumn.minWidth = 100
        nameColumn.sortDescriptorPrototype = NSSortDescriptor(key: "name", ascending: true)
        tableView.addTableColumn(nameColumn)

        let pathColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path"))
        pathColumn.title = "Path"
        pathColumn.width = 300
        pathColumn.minWidth = 100
        tableView.addTableColumn(pathColumn)

        let sizeColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("size"))
        sizeColumn.title = "Size"
        sizeColumn.width = 80
        sizeColumn.minWidth = 60
        tableView.addTableColumn(sizeColumn)

        let dateColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("date"))
        dateColumn.title = "Modified"
        dateColumn.width = 120
        dateColumn.minWidth = 80
        tableView.addTableColumn(dateColumn)

        tableView.delegate = context.coordinator
        tableView.dataSource = context.coordinator
        tableView.target = context.coordinator
        tableView.doubleAction = #selector(Coordinator.doubleClick(_:))

        // Context menu
        let menu = NSMenu()
        menu.addItem(
            NSMenuItem(
                title: "Open", action: #selector(Coordinator.openFile(_:)), keyEquivalent: ""))
        menu.addItem(
            NSMenuItem(
                title: "Reveal in Finder", action: #selector(Coordinator.revealInFinder(_:)),
                keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(
            NSMenuItem(
                title: "Copy Path", action: #selector(Coordinator.copyPath(_:)), keyEquivalent: ""))
        menu.addItem(
            NSMenuItem(
                title: "Copy Name", action: #selector(Coordinator.copyName(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(
            NSMenuItem(
                title: "Quick Look", action: #selector(Coordinator.quickLook(_:)),
                keyEquivalent: " "))
        tableView.menu = menu

        scrollView.documentView = tableView

        context.coordinator.tableView = tableView

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.files = files
        context.coordinator.tableView?.reloadData()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(files: files, selectedFileId: $selectedFileId)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
        var files: [FileInfo]
        @Binding var selectedFileId: Int64?
        weak var tableView: NSTableView?

        init(files: [FileInfo], selectedFileId: Binding<Int64?>) {
            self.files = files
            self._selectedFileId = selectedFileId
        }

        // MARK: - Data Source

        func numberOfRows(in tableView: NSTableView) -> Int {
            files.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
            -> NSView?
        {
            guard row < files.count else { return nil }
            let file = files[row]

            let identifier = tableColumn?.identifier ?? NSUserInterfaceItemIdentifier("")

            let cellView =
                tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView
                ?? {
                    let cell = NSTableCellView()
                    cell.identifier = identifier

                    let textField = NSTextField(labelWithString: "")
                    textField.translatesAutoresizingMaskIntoConstraints = false
                    textField.lineBreakMode = .byTruncatingMiddle
                    textField.font = .systemFont(ofSize: 12)
                    cell.addSubview(textField)
                    cell.textField = textField

                    if identifier.rawValue == "icon" {
                        let imageView = NSImageView()
                        imageView.translatesAutoresizingMaskIntoConstraints = false
                        cell.addSubview(imageView)
                        cell.imageView = imageView

                        NSLayoutConstraint.activate([
                            imageView.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
                            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                            imageView.widthAnchor.constraint(equalToConstant: 18),
                            imageView.heightAnchor.constraint(equalToConstant: 18),
                        ])
                    } else {
                        NSLayoutConstraint.activate([
                            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
                            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
                            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                        ])
                    }

                    return cell
                }()

            switch identifier.rawValue {
            case "icon":
                let icon = NSWorkspace.shared.icon(forFile: file.path)
                icon.size = NSSize(width: 18, height: 18)
                cellView.imageView?.image = icon

            case "name":
                cellView.textField?.stringValue = file.fullName

            case "path":
                cellView.textField?.stringValue = file.parentPath
                cellView.textField?.textColor = .secondaryLabelColor

            case "size":
                cellView.textField?.stringValue = file.formattedSize
                cellView.textField?.alignment = .right

            case "date":
                cellView.textField?.stringValue = file.formattedDate

            default:
                break
            }

            return cellView
        }

        // MARK: - Delegate

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard let tableView = tableView else { return }
            let row = tableView.selectedRow
            if row >= 0 && row < files.count {
                selectedFileId = files[row].id
            } else {
                selectedFileId = nil
            }
        }

        // MARK: - Actions

        private var selectedFile: FileInfo? {
            guard let tableView = tableView else { return nil }
            let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
            guard row >= 0 && row < files.count else { return nil }
            return files[row]
        }

        @objc func doubleClick(_ sender: Any?) {
            guard let file = selectedFile else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: file.path))
        }

        @objc func openFile(_ sender: Any?) {
            guard let file = selectedFile else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: file.path))
        }

        @objc func revealInFinder(_ sender: Any?) {
            guard let file = selectedFile else { return }
            NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath: "")
        }

        @objc func copyPath(_ sender: Any?) {
            guard let file = selectedFile else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(file.path, forType: .string)
        }

        @objc func copyName(_ sender: Any?) {
            guard let file = selectedFile else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(file.fullName, forType: .string)
        }

        @objc func quickLook(_ sender: Any?) {
            guard let file = selectedFile else { return }
            // Quick Look would require QLPreviewPanel integration
            NSWorkspace.shared.open(URL(fileURLWithPath: file.path))
        }
    }
}
