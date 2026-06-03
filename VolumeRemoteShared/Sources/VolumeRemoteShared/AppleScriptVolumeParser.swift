import Foundation

/// Parses the output of AppleScript's `get volume settings` command.
/// Returns nil when required keys are absent — callers should apply their own defaults.
public struct AppleScriptVolumeParser {
    public init() {}

    public func parse(_ output: String) -> (volume: Int, muted: Bool)? {
        guard !output.isEmpty else { return nil }
        var vol: Int?
        var muted: Bool?
        for part in output.components(separatedBy: ",") {
            let kv = part.trimmingCharacters(in: .whitespaces).components(separatedBy: ":")
            guard kv.count == 2 else { continue }
            let key = kv[0].trimmingCharacters(in: .whitespaces)
            let val = kv[1].trimmingCharacters(in: .whitespaces)
            if key == "output volume", let n = Int(val) { vol = n }
            if key == "output muted" { muted = val == "true" }
        }
        guard let v = vol, let m = muted else { return nil }
        return (volume: v, muted: m)
    }
}
