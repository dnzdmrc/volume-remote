// Accessibility is required for CGEvent mouse/keyboard injection.
// Input Monitoring is NOT required for injection (only for capture/listening).
// Automation is only triggered if osascript fallback paths are hit — macOS prompts automatically.

import AppKit
import ApplicationServices

struct PermissionManager {

    /// Prompt the user via the system Accessibility dialog.
    /// Does nothing if permission is already granted.
    static func requestAccessibility() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true]
        _ = AXIsProcessTrustedWithOptions(options)
    }

}
