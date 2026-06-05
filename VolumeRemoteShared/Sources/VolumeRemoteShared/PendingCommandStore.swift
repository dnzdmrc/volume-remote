import Foundation

public enum PendingCommandStore {
    private static let fileName = "PendingCommands.json"
    private static let lockFileName = "PendingCommands.lock"
    private static let expirySeconds: TimeInterval = 60

    public struct PendingEntry: Codable {
        public let command: RemoteCommand
        public let enqueuedAt: Date
    }

    public static func append(_ command: RemoteCommand) {
        withFileLock {
            var entries = read()
            entries.append(PendingEntry(command: command, enqueuedAt: Date()))
            write(entries)
        }
    }

    public static func drain() -> [RemoteCommand] {
        withFileLock {
            let entries = read()
            write([])
            let now = Date()
            return entries
                .filter { now.timeIntervalSince($0.enqueuedAt) <= expirySeconds }
                .map(\.command)
        }
    }

    private static func read() -> [PendingEntry] {
        guard let url = fileURL(),
              let data = try? Data(contentsOf: url) else { return [] }
        if let entries = try? JSONDecoder().decode([PendingEntry].self, from: data) {
            return entries
        }
        return []
    }

    private static func write(_ entries: [PendingEntry]) {
        guard let url = fileURL(),
              let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func fileURL() -> URL? {
        SharedState.containerURL()?.appendingPathComponent(fileName)
    }

    private static func lockURL() -> URL? {
        SharedState.containerURL()?.appendingPathComponent(lockFileName)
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
