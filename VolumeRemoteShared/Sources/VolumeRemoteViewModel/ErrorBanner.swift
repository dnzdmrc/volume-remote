import Foundation

public struct ErrorBanner: Identifiable, Equatable, Sendable {
    public enum Severity: Sendable { case transient, blocking }
    public let id = UUID()
    public let title: String
    public let detail: String
    public let severity: Severity
    public static func == (lhs: ErrorBanner, rhs: ErrorBanner) -> Bool { lhs.id == rhs.id }

    public init(title: String, detail: String, severity: Severity) {
        self.title = title
        self.detail = detail
        self.severity = severity
    }
}

public func mapToErrorBanner(_ error: Error) -> ErrorBanner? {
    if let rce = error as? RemoteControllerError {
        switch rce {
        case .disconnected: return nil
        case .serverError(let msg) where msg.contains("accessibilityDenied"):
            return ErrorBanner(title: "Accessibility required",
                               detail: "Grant access on the Mac: System Settings → Privacy & Security → Accessibility.",
                               severity: .blocking)
        case .serverError(let msg):
            return ErrorBanner(title: "Mac error", detail: msg, severity: .transient)
        case .unexpectedResponse:
            return ErrorBanner(title: "Unexpected response", detail: "Try again.", severity: .transient)
        case .timedOut:
            return ErrorBanner(title: "No response", detail: "Mac didn't respond in time.", severity: .transient)
        default:
            break
        }
    }
    return ErrorBanner(title: "Couldn't reach Mac", detail: "", severity: .transient)
}
