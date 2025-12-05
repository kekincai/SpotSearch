import Foundation
import SQLite3

/// SQLite database manager for file indexing
final class FileDatabase {
    static let shared = FileDatabase()

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.spotsearch.database", qos: .userInitiated)

    private var dbPath: String {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!
        let appDir = appSupport.appendingPathComponent("SpotSearch", isDirectory: true)

        // Create directory if needed
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)

        return appDir.appendingPathComponent("files.db").path
    }

    private init() {
        openDatabase()
        createTables()
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: - Database Setup

    private func openDatabase() {
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            print("Error opening database: \(String(cString: sqlite3_errmsg(db)))")
        }

        // Enable WAL mode for better concurrent performance
        execute("PRAGMA journal_mode=WAL")
        execute("PRAGMA synchronous=NORMAL")
        execute("PRAGMA cache_size=10000")
    }

    private func createTables() {
        let createFilesTable = """
            CREATE TABLE IF NOT EXISTS files (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                path TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                extension TEXT,
                size INTEGER DEFAULT 0,
                inode INTEGER DEFAULT 0,
                ctime REAL,
                mtime REAL,
                is_directory INTEGER DEFAULT 0
            );
            """

        let createIndexes = """
            CREATE INDEX IF NOT EXISTS idx_name ON files(name COLLATE NOCASE);
            CREATE INDEX IF NOT EXISTS idx_extension ON files(extension);
            CREATE INDEX IF NOT EXISTS idx_path ON files(path);
            """

        let createFTS = """
            CREATE VIRTUAL TABLE IF NOT EXISTS files_fts USING fts5(
                name, 
                path,
                content='files',
                content_rowid='id'
            );
            """

        let createTriggers = """
            CREATE TRIGGER IF NOT EXISTS files_ai AFTER INSERT ON files BEGIN
                INSERT INTO files_fts(rowid, name, path) VALUES (new.id, new.name, new.path);
            END;

            CREATE TRIGGER IF NOT EXISTS files_ad AFTER DELETE ON files BEGIN
                INSERT INTO files_fts(files_fts, rowid, name, path) VALUES('delete', old.id, old.name, old.path);
            END;

            CREATE TRIGGER IF NOT EXISTS files_au AFTER UPDATE ON files BEGIN
                INSERT INTO files_fts(files_fts, rowid, name, path) VALUES('delete', old.id, old.name, old.path);
                INSERT INTO files_fts(rowid, name, path) VALUES (new.id, new.name, new.path);
            END;
            """

        execute(createFilesTable)
        execute(createIndexes)
        execute(createFTS)
        execute(createTriggers)
    }

    // MARK: - CRUD Operations

    /// Insert a single file record
    func insert(_ file: FileInfo) -> Int64 {
        var lastId: Int64 = 0
        queue.sync {
            let sql = """
                INSERT OR REPLACE INTO files (path, name, extension, size, inode, ctime, mtime, is_directory)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """

            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, file.path, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, file.name, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 3, file.ext, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int64(stmt, 4, file.size)
                sqlite3_bind_int64(stmt, 5, Int64(file.inode))
                sqlite3_bind_double(stmt, 6, file.ctime.timeIntervalSince1970)
                sqlite3_bind_double(stmt, 7, file.mtime.timeIntervalSince1970)
                sqlite3_bind_int(stmt, 8, file.isDirectory ? 1 : 0)

                if sqlite3_step(stmt) == SQLITE_DONE {
                    lastId = sqlite3_last_insert_rowid(db)
                }
            }
            sqlite3_finalize(stmt)
        }
        return lastId
    }

    /// Batch insert files for better performance
    func batchInsert(_ files: [FileInfo], progress: ((Int) -> Void)? = nil) {
        queue.sync {
            execute("BEGIN TRANSACTION")

            let sql = """
                INSERT OR REPLACE INTO files (path, name, extension, size, inode, ctime, mtime, is_directory)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """

            var stmt: OpaquePointer?
            sqlite3_prepare_v2(db, sql, -1, &stmt, nil)

            for (index, file) in files.enumerated() {
                sqlite3_reset(stmt)
                sqlite3_bind_text(stmt, 1, file.path, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, file.name, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 3, file.ext, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int64(stmt, 4, file.size)
                sqlite3_bind_int64(stmt, 5, Int64(file.inode))
                sqlite3_bind_double(stmt, 6, file.ctime.timeIntervalSince1970)
                sqlite3_bind_double(stmt, 7, file.mtime.timeIntervalSince1970)
                sqlite3_bind_int(stmt, 8, file.isDirectory ? 1 : 0)
                sqlite3_step(stmt)

                if (index + 1) % 1000 == 0 {
                    progress?(index + 1)
                }
            }

            sqlite3_finalize(stmt)
            execute("COMMIT")
        }
    }

    /// Delete a file by path
    func delete(path: String) {
        queue.sync {
            var stmt: OpaquePointer?
            let sql = "DELETE FROM files WHERE path = ?"
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, path, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    /// Delete all files under a directory path
    func deleteDirectory(path: String) {
        queue.sync {
            var stmt: OpaquePointer?
            let sql = "DELETE FROM files WHERE path LIKE ? OR path = ?"
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                let pattern = path + "/%"
                sqlite3_bind_text(stmt, 1, pattern, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, path, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    /// Update path for moved directory (batch update)
    func updateMovedDirectory(from oldPath: String, to newPath: String) {
        queue.sync {
            execute("BEGIN TRANSACTION")

            // Update the directory itself
            var stmt: OpaquePointer?
            let sql1 = "UPDATE files SET path = ? WHERE path = ?"
            if sqlite3_prepare_v2(db, sql1, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, newPath, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, oldPath, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)

            // Update all children
            let sql2 = "UPDATE files SET path = ? || substr(path, ?) WHERE path LIKE ?"
            if sqlite3_prepare_v2(db, sql2, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, newPath, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(stmt, 2, Int32(oldPath.count + 1))
                let pattern = oldPath + "/%"
                sqlite3_bind_text(stmt, 3, pattern, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)

            execute("COMMIT")
        }
    }

    /// Clear all records
    func clearAll() {
        queue.sync {
            execute("DELETE FROM files")
            execute("DELETE FROM files_fts")
            execute("VACUUM")
        }
    }

    /// Get total file count
    func count() -> Int {
        var result = 0
        queue.sync {
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM files", -1, &stmt, nil) == SQLITE_OK {
                if sqlite3_step(stmt) == SQLITE_ROW {
                    result = Int(sqlite3_column_int64(stmt, 0))
                }
            }
            sqlite3_finalize(stmt)
        }
        return result
    }

    // MARK: - Search

    /// Search files by name prefix (fast)
    func searchByPrefix(_ prefix: String, limit: Int = 100) -> [FileInfo] {
        var results: [FileInfo] = []
        queue.sync {
            var stmt: OpaquePointer?
            let sql = """
                SELECT id, path, name, extension, size, inode, ctime, mtime, is_directory 
                FROM files 
                WHERE name LIKE ? 
                ORDER BY name COLLATE NOCASE 
                LIMIT ?
                """

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                let pattern = prefix + "%"
                sqlite3_bind_text(stmt, 1, pattern, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(stmt, 2, Int32(limit))

                while sqlite3_step(stmt) == SQLITE_ROW {
                    results.append(fileInfoFromStatement(stmt))
                }
            }
            sqlite3_finalize(stmt)
        }
        return results
    }

    /// Search files using FTS (full-text search)
    func searchFTS(_ query: String, limit: Int = 100) -> [FileInfo] {
        var results: [FileInfo] = []
        queue.sync {
            var stmt: OpaquePointer?
            let sql = """
                SELECT f.id, f.path, f.name, f.extension, f.size, f.inode, f.ctime, f.mtime, f.is_directory
                FROM files f
                INNER JOIN files_fts fts ON f.id = fts.rowid
                WHERE files_fts MATCH ?
                ORDER BY rank
                LIMIT ?
                """

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                // FTS5 query format
                let ftsQuery = query.split(separator: " ").map { "\($0)*" }.joined(separator: " ")
                sqlite3_bind_text(stmt, 1, ftsQuery, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(stmt, 2, Int32(limit))

                while sqlite3_step(stmt) == SQLITE_ROW {
                    results.append(fileInfoFromStatement(stmt))
                }
            }
            sqlite3_finalize(stmt)
        }
        return results
    }

    /// Search files by extension
    func searchByExtension(_ ext: String, limit: Int = 100) -> [FileInfo] {
        var results: [FileInfo] = []
        queue.sync {
            var stmt: OpaquePointer?
            let sql = """
                SELECT id, path, name, extension, size, inode, ctime, mtime, is_directory 
                FROM files 
                WHERE extension = ? 
                ORDER BY name COLLATE NOCASE 
                LIMIT ?
                """

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, ext.lowercased(), -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(stmt, 2, Int32(limit))

                while sqlite3_step(stmt) == SQLITE_ROW {
                    results.append(fileInfoFromStatement(stmt))
                }
            }
            sqlite3_finalize(stmt)
        }
        return results
    }

    /// Search files containing substring in name
    func searchContains(_ substring: String, limit: Int = 100) -> [FileInfo] {
        var results: [FileInfo] = []
        queue.sync {
            var stmt: OpaquePointer?
            let sql = """
                SELECT id, path, name, extension, size, inode, ctime, mtime, is_directory 
                FROM files 
                WHERE name LIKE ? 
                ORDER BY name COLLATE NOCASE 
                LIMIT ?
                """

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                let pattern = "%" + substring + "%"
                sqlite3_bind_text(stmt, 1, pattern, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(stmt, 2, Int32(limit))

                while sqlite3_step(stmt) == SQLITE_ROW {
                    results.append(fileInfoFromStatement(stmt))
                }
            }
            sqlite3_finalize(stmt)
        }
        return results
    }

    // MARK: - Helpers

    private func execute(_ sql: String) {
        var errmsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errmsg) != SQLITE_OK {
            if let errmsg = errmsg {
                print("SQL Error: \(String(cString: errmsg))")
                sqlite3_free(errmsg)
            }
        }
    }

    private func fileInfoFromStatement(_ stmt: OpaquePointer?) -> FileInfo {
        let id = sqlite3_column_int64(stmt, 0)
        let path = String(cString: sqlite3_column_text(stmt, 1))
        let name = String(cString: sqlite3_column_text(stmt, 2))
        let ext: String? = sqlite3_column_text(stmt, 3).map { String(cString: $0) }
        let size = sqlite3_column_int64(stmt, 4)
        let inode = UInt64(sqlite3_column_int64(stmt, 5))
        let ctime = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 6))
        let mtime = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 7))
        let isDirectory = sqlite3_column_int(stmt, 8) == 1

        return FileInfo(
            id: id, path: path, name: name, ext: ext,
            size: size, inode: inode, ctime: ctime, mtime: mtime,
            isDirectory: isDirectory
        )
    }
}

// MARK: - SQLite Transient Constant
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
