// Accessibility is required for CGEvent mouse/keyboard injection.
// Input Monitoring is NOT required for injection (only for capture/listening).
// Automation is only triggered if osascript fallback paths are hit — macOS prompts automatically.

import AppKit
import ApplicationServices

struct PermissionManager {

    /// Synchronous check; call before every CGEvent operation.
    static func isAccessibilityGranted() -> Bool {
        return AXIsProcessTrusted()
    }

    /// Prompt the user via the system Accessibility dialog.
    /// Does nothing if permission is already granted.
    static func requestAccessibility() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true]
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Open System Settings → Privacy & Security → Accessibility directly.
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
