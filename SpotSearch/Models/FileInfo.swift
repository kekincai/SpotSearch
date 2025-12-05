import Foundation

/// Represents a file or directory in the indexed filesystem
struct FileInfo: Identifiable, Hashable, Codable {
    let id: Int64
    let path: String
    let name: String
    let ext: String?
    let size: Int64
    let inode: UInt64
    let ctime: Date
    let mtime: Date
    let isDirectory: Bool
    
    /// Parent directory path
    var parentPath: String {
        (path as NSString).deletingLastPathComponent
    }
    
    /// Full filename with extension
    var fullName: String {
        if let ext = ext, !ext.isEmpty {
            return "\(name).\(ext)"
        }
        return name
    }
    
    /// Human-readable file size
    var formattedSize: String {
        if isDirectory {
            return "--"
        }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }
    
    /// Human-readable modification date
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: mtime)
    }
    
    // MARK: - Initialization from file system
    
    init(id: Int64 = 0, path: String, attributes: [FileAttributeKey: Any]) {
        self.id = id
        self.path = path
        
        let url = URL(fileURLWithPath: path)
        let pathExtension = url.pathExtension
        let lastComponent = url.lastPathComponent
        
        // Extract name without extension
        if pathExtension.isEmpty {
            self.name = lastComponent
            self.ext = nil
        } else {
            self.name = String(lastComponent.dropLast(pathExtension.count + 1))
            self.ext = pathExtension.lowercased()
        }
        
        self.size = (attributes[.size] as? Int64) ?? 0
        self.inode = (attributes[.systemFileNumber] as? UInt64) ?? 0
        self.ctime = (attributes[.creationDate] as? Date) ?? Date()
        self.mtime = (attributes[.modificationDate] as? Date) ?? Date()
        self.isDirectory = (attributes[.type] as? FileAttributeType) == .typeDirectory
    }
    
    // MARK: - Initialization from database
    
    init(id: Int64, path: String, name: String, ext: String?, size: Int64, 
         inode: UInt64, ctime: Date, mtime: Date, isDirectory: Bool) {
        self.id = id
        self.path = path
        self.name = name
        self.ext = ext
        self.size = size
        self.inode = inode
        self.ctime = ctime
        self.mtime = mtime
        self.isDirectory = isDirectory
    }
}

// MARK: - Comparable for sorting

extension FileInfo: Comparable {
    static func < (lhs: FileInfo, rhs: FileInfo) -> Bool {
        lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}
