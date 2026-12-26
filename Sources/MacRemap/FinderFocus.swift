import ApplicationServices
import Cocoa

// MARK: - Finder Focus

/// Decides whether a keystroke would land on files in Finder, as opposed to another
/// app, a text field (renaming, search, Go to Folder) or a dialog.
enum FinderFocus {
    private static let finderBundleID = "com.apple.finder"
    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]
    private static let dialogSubroles: Set<String> = [kAXDialogSubrole, kAXSystemDialogSubrole]

    /// Keeps a busy Finder from stalling the event tap, which runs on the main thread.
    private static let messagingTimeout: Float = 0.25

    /// False whenever the focus can't be determined, so the original input passes through.
    static var isOnFiles: Bool {
        guard let finder = NSWorkspace.shared.frontmostApplication,
              finder.bundleIdentifier == finderBundleID
        else { return false }

        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeout)

        // Panels such as Spotlight take keyboard focus while Finder stays frontmost,
        // so the focused element has to belong to Finder too.
        guard let focused = element(kAXFocusedUIElementAttribute, of: systemWide),
              processID(of: focused) == finder.processIdentifier,
              let role = string(kAXRoleAttribute, of: focused),
              !textRoles.contains(role)
        else { return false }

        return !isInDialog(focused)
    }

    private static func isInDialog(_ focused: AXUIElement) -> Bool {
        // The desktop may not report a containing window.
        guard let container = element(kAXTopLevelUIElementAttribute, of: focused) else { return false }

        if string(kAXRoleAttribute, of: container) == kAXSheetRole { return true }
        return string(kAXSubroleAttribute, of: container).map(dialogSubroles.contains) ?? false
    }

    // MARK: - Accessibility Helpers

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func element(_ name: String, of element: AXUIElement) -> AXUIElement? {
        guard let value = attribute(name, of: element),
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    private static func string(_ name: String, of element: AXUIElement) -> String? {
        attribute(name, of: element) as? String
    }

    private static func processID(of element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }
}
