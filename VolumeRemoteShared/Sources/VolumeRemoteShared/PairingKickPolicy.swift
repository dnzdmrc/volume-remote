import Foundation

/// Decides whether an unauthenticated peer may be kicked (server restart).
/// A peer is only kicked once pairing has been idle for a full window —
/// recent activity (challenge sent, PIN submitted) defers the kick so a
/// slow first-time user is never disconnected mid-submit.
public enum PairingKickPolicy {
    public static func shouldKick(lastActivity: Date?, now: Date, idleWindow: TimeInterval) -> Bool {
        guard let lastActivity else { return true }
        return now.timeIntervalSince(lastActivity) >= idleWindow
    }
}
