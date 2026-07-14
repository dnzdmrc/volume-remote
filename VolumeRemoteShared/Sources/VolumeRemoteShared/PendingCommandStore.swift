import Foundation

public enum PendingCommandStore {
    private static let fileName = "PendingCommands.json"
    private static let lockFileName = "PendingCommands.lock"
    private static let expirySeconds: TimeInterval = 60
    static let maxEntries = 64

    // Test seam: when set, replaces SharedState.containerURL() for all IO.
    // Production code must leave this nil. Tests must never touch the real
    // app-group container (requires entitlements the test runner lacks anyway).
    public static var containerURLOverride: URL? = nil

    // Optional error hook — nil by default (silent in production).
    // Tests inject a closure to assert that IO or decode errors are surfaced.
    public static var onError: ((String) -> Void)? = nil

    // Test seam for time: when non-nil, drain() uses this as "now" instead of
    // Date() so tests can simulate expired entries without sleeping.
    static var nowOverride: Date? = nil

    public struct PendingEntry: Codable {
        public let command: RemoteCommand
        public let enqueuedAt: Date
    }

    public static func append(_ command: RemoteCommand) {
        withFileLock {
            var entries = read()
            entries.append(PendingEntry(command: command, enqueuedAt: Date()))
            // Cap at maxEntries — drop oldest to prevent unbounded growth when
            // the Mac is unreachable for a long time.
            if entries.count > maxEntries {
                entries.removeFirst(entries.count - maxEntries)
            }
            write(entries)
        }
    }

    // Drain-before-execute tradeoff: we write [] before filtering by expiry.
    // If the process is killed between write([]) and the caller executing the
    // commands, those commands are lost rather than re-executed on next launch.
    // This is intentional — this store has a single consumer (the main app on
    // reconnect) and re-executing widget volume/media commands on a fresh session
    // is worse than losing them. Best-effort delivery is the design goal.
    public static func drain() -> [RemoteCommand] {
        withFileLock {
            let entries = read()
            write([])
            let now = nowOverride ?? Date()
            return entries
                .filter { now.timeIntervalSince($0.enqueuedAt) <= expirySeconds }
                .map(\.command)
        }
    }

    private static func read() -> [PendingEntry] {
        guard let url = fileURL() else { return [] }
        do {
            let data = try Data(contentsOf: url)
            do {
                return try JSONDecoder().decode([PendingEntry].self, from: data)
            } catch {
                onError?("PendingCommandStore: corrupt JSON at \(url.lastPathComponent): \(error)")
                return []
            }
        } catch {
            // File-not-found is expected on first run; other errors are notable.
            let nsErr = error as NSError
            if nsErr.domain != NSCocoaErrorDomain || nsErr.code != NSFileReadNoSuchFileError {
                onError?("PendingCommandStore: read failed: \(error)")
            }
            return []
        }
    }

    private static func write(_ entries: [PendingEntry]) {
        guard let url = fileURL() else {
            onError?("PendingCommandStore: no container URL, write skipped")
            return
        }
        do {
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: .atomic)
        } catch {
            onError?("PendingCommandStore: write failed: \(error)")
        }
    }

    private static func fileURL() -> URL? {
        (containerURLOverride ?? SharedState.containerURL())?.appendingPathComponent(fileName)
    }

    private static func lockURL() -> URL? {
        (containerURLOverride ?? SharedState.containerURL())?.appendingPathComponent(lockFileName)
    }

    @discardableResult
    private static func withFileLock<T>(_ body: () -> T) -> T {
        guard let lockPath = lockURL()?.path else { return body() }
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return body() }
        defer { close(fd) }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }
        return body()
    }
}
