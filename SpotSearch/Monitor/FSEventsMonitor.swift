import CoreServices
import Foundation

/// Real-time file system monitoring using FSEvents
final class FSEventsMonitor {

    // MARK: - Properties

    private var streamRef: FSEventStreamRef?
    private let paths: [String]
    private let callback: EventCallback
    private let queue = DispatchQueue(label: "com.spotsearch.fsevents", qos: .utility)

    typealias EventCallback = (FSEvent) -> Void

    // MARK: - Event Types

    enum FSEvent {
        case created(path: String)
        case deleted(path: String)
        case modified(path: String)
        case renamed(path: String)
        case directoryCreated(path: String)
        case directoryDeleted(path: String)
        case rootChanged
    }

    // MARK: - Initialization

    init(paths: [String], callback: @escaping EventCallback) {
        self.paths = paths
        self.callback = callback
    }

    deinit {
        stop()
    }

    // MARK: - Control

    /// Start monitoring file system events
    func start() {
        guard streamRef == nil else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags: FSEventStreamCreateFlags = UInt32(
            kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagNoDefer
        )

        streamRef = FSEventStreamCreate(
            kCFAllocatorDefault,
            fsEventCallback,
            &context,
            paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1,  // 100ms latency
            flags
        )

        guard let streamRef = streamRef else {
            print("Failed to create FSEventStream")
            return
        }

        FSEventStreamSetDispatchQueue(streamRef, queue)
        FSEventStreamStart(streamRef)

        print("FSEventsMonitor started for paths: \(paths)")
    }

    /// Stop monitoring
    func stop() {
        guard let streamRef = streamRef else { return }

        FSEventStreamStop(streamRef)
        FSEventStreamInvalidate(streamRef)
        FSEventStreamRelease(streamRef)
        self.streamRef = nil

        print("FSEventsMonitor stopped")
    }

    /// Restart monitoring with new paths
    func restart(paths: [String]) {
        stop()
        // Create new monitor with updated paths
        let newMonitor = FSEventsMonitor(paths: paths, callback: callback)
        newMonitor.start()
    }

    // MARK: - Event Processing

    fileprivate func handleEvents(
        numEvents: Int,
        eventPaths: [String],
        eventFlags: [FSEventStreamEventFlags]
    ) {
        for i in 0..<numEvents {
            let path = eventPaths[i]
            let flags = eventFlags[i]

            // Root path changed (volume mount/unmount, etc)
            if (flags & UInt32(kFSEventStreamEventFlagRootChanged)) != 0 {
                callback(.rootChanged)
                continue
            }

            let isDirectory = (flags & UInt32(kFSEventStreamEventFlagItemIsDir)) != 0
            let isFile = (flags & UInt32(kFSEventStreamEventFlagItemIsFile)) != 0
            let isCreated = (flags & UInt32(kFSEventStreamEventFlagItemCreated)) != 0
            let isRemoved = (flags & UInt32(kFSEventStreamEventFlagItemRemoved)) != 0
            let isRenamed = (flags & UInt32(kFSEventStreamEventFlagItemRenamed)) != 0
            let isModified = (flags & UInt32(kFSEventStreamEventFlagItemModified)) != 0

            // Handle directory events
            if isDirectory {
                if isCreated {
                    callback(.directoryCreated(path: path))
                } else if isRemoved {
                    callback(.directoryDeleted(path: path))
                } else if isRenamed {
                    // Check if path exists to determine if it's source or destination
                    if FileManager.default.fileExists(atPath: path) {
                        callback(.directoryCreated(path: path))
                    } else {
                        callback(.directoryDeleted(path: path))
                    }
                }
            }

            // Handle file events
            if isFile {
                if isCreated {
                    callback(.created(path: path))
                } else if isRemoved {
                    callback(.deleted(path: path))
                } else if isRenamed {
                    // Renamed is complex - could be rename or move
                    callback(.renamed(path: path))
                } else if isModified {
                    callback(.modified(path: path))
                }
            }
        }
    }
}

// MARK: - C Callback

private func fsEventCallback(
    streamRef: ConstFSEventStreamRef,
    clientCallBackInfo: UnsafeMutableRawPointer?,
    numEvents: Int,
    eventPaths: UnsafeMutableRawPointer,
    eventFlags: UnsafePointer<FSEventStreamEventFlags>,
    eventIds: UnsafePointer<FSEventStreamEventId>
) {
    guard let info = clientCallBackInfo else { return }

    let monitor = Unmanaged<FSEventsMonitor>.fromOpaque(info).takeUnretainedValue()

    // Convert C arrays to Swift arrays
    let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as! [String]
    let flags = Array(UnsafeBufferPointer(start: eventFlags, count: numEvents))

    monitor.handleEvents(numEvents: numEvents, eventPaths: paths, eventFlags: flags)
}
