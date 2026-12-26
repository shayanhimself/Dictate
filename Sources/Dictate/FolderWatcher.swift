import CoreServices
import Foundation

/// Reports changes to the files in a folder, whether they are edited in place or replaced.
final class FolderWatcher {
    private final class Handler: Sendable {
        let call: @MainActor @Sendable () -> Void
        init(_ call: @escaping @MainActor @Sendable () -> Void) { self.call = call }
    }

    /// Lets an editor finish writing.
    private static let delay: TimeInterval = 0.2

    private var stream: FSEventStreamRef?

    /// - Parameter folder: must exist.
    init(_ folder: URL, onChange: @escaping @MainActor @Sendable () -> Void) {
        // The stream retains the handler, and releases it when the stream itself is released.
        let handler = Handler(onChange)
        defer { withExtendedLifetime(handler) {} }
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                return UnsafeRawPointer(Unmanaged<Handler>.fromOpaque(info).retain().toOpaque())
            },
            release: { info in
                if let info { Unmanaged<Handler>.fromOpaque(info).release() }
            },
            copyDescription: nil)
        stream = FSEventStreamCreate(
            nil,
            { _, info, _, _, _, _ in
                guard let info else { return }
                let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
                // Events arrive on the main queue, set below.
                MainActor.assumeIsolated { handler.call() }
            },
            &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), Self.delay,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
