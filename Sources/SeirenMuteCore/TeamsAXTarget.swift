import AppKit
import ApplicationServices

/// Microsoft Teams, driven through the macOS Accessibility API.
///
/// Finds the meeting toolbar's mic button in Teams' accessibility tree, reads
/// whether it offers "Mute" or "Unmute", and presses it with AXPress — no
/// focus change, no keystrokes. Needs Accessibility permission. The matching
/// rules live in `TeamsMicButton`; `dumpButtons()` shows what Teams exposes
/// when they need adjusting.
public final class TeamsAXTarget: MuteTarget {
    public let name = "Teams"
    static let bundleIDs = ["com.microsoft.teams2", "com.microsoft.teams"]
    /// While no call is found, don't rewalk the tree more often than this.
    static let idleRescanInterval: TimeInterval = 5
    static let nodeBudget = 40_000

    private var cachedButton: AXUIElement?
    private var lastEmptyScan: Date?

    public init() {}

    public func prepareForUserAction() {
        lastEmptyScan = nil
    }

    public func currentState() throws -> AppMuteState {
        guard let app = Self.runningTeams else {
            cachedButton = nil
            return .notInCall
        }
        guard AXIsProcessTrusted() else { throw TeamsError.notTrusted }

        if let button = cachedButton, let state = TeamsMicButton.state(of: AXNode(button)) {
            return state
        }
        cachedButton = nil
        if let last = lastEmptyScan, Date().timeIntervalSince(last) < Self.idleRescanInterval {
            return .notInCall
        }
        guard let (button, state) = Self.findMicButton(in: app) else {
            lastEmptyScan = Date()
            return .notInCall
        }
        cachedButton = button
        lastEmptyScan = nil
        return state
    }

    public func toggle() throws {
        guard let button = cachedButton else { return }
        let err = AXUIElementPerformAction(button, kAXPressAction as CFString)
        guard err == .success else { throw TeamsError.pressFailed(err.rawValue) }
    }

    static var runningTeams: NSRunningApplication? {
        bundleIDs.lazy.compactMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0).first
        }.first
    }

    static func appElement(_ app: NSRunningApplication) -> AXUIElement {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // Chromium/Electron-based apps only build their web accessibility tree
        // when asked; harmless for apps that ignore it.
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        return element
    }

    static func findMicButton(in app: NSRunningApplication) -> (AXUIElement, AppMuteState)? {
        var found: (AXUIElement, AppMuteState)?
        walk(appElement(app)) { node in
            guard let state = TeamsMicButton.state(of: node) else { return true }
            found = (node.element, state)
            return false
        }
        return found
    }

    /// Lists every button-like element in Teams, for tuning `TeamsMicButton`.
    public static func dumpButtons() throws -> [String] {
        guard let app = runningTeams else { return ["Teams is not running"] }
        guard AXIsProcessTrusted() else { throw TeamsError.notTrusted }
        var lines: [String] = []
        walk(appElement(app)) { node in
            if TeamsMicButton.buttonRoles.contains(node.role ?? "") {
                let match = TeamsMicButton.state(of: node).map { "  <== mic: \($0)" } ?? ""
                lines.append("\(node.summary)\(match)")
            }
            return true
        }
        return lines.isEmpty ? ["no buttons found (is a Teams window open?)"] : lines
    }

    /// Depth-first walk; `visit` returns false to stop.
    static func walk(_ root: AXUIElement, visit: (AXNode) -> Bool) {
        var stack = [root]
        var seen = 0
        while let element = stack.popLast(), seen < nodeBudget {
            seen += 1
            let node = AXNode(element)
            if !visit(node) { return }
            stack.append(contentsOf: node.children.reversed())
        }
    }
}

public enum TeamsError: Error, CustomStringConvertible {
    case notTrusted
    case pressFailed(Int32)

    public var description: String {
        switch self {
        case .notTrusted:
            "no Accessibility permission — allow it in System Settings → Privacy & Security → Accessibility"
        case .pressFailed(let code):
            "pressing the mic button failed (AXError \(code))"
        }
    }
}

/// The fields of an accessibility element that button matching looks at.
public protocol AXLabelled {
    var role: String? { get }
    var domIdentifier: String? { get }
    var labels: [String] { get }
}

/// Decides whether an element is Teams' own mic toggle, and its state.
public enum TeamsMicButton {
    static let buttonRoles: Set<String> = ["AXButton", "AXCheckBox", "AXToggle", "AXMenuButton"]
    static let domIdentifiers: Set<String> = ["microphone-button", "mic-button"]

    /// Whole-label forms Teams uses for its toolbar mic button, e.g. "Mute",
    /// "Unmute mic", "Mute (⇧ ⌘ M)". Anchored so roster entries such as
    /// "Mute Alex" or "Mute all" never match.
    nonisolated(unsafe) static let labelPattern = /^(?i)(un)?mute(\s+(mic|microphone))?\s*(\(.*\))?$/

    /// nil if this is not the mic button; otherwise what the button shows.
    public static func state(of node: some AXLabelled) -> AppMuteState? {
        guard let role = node.role, buttonRoles.contains(role) else { return nil }
        let byID = node.domIdentifier.map(domIdentifiers.contains) ?? false
        for label in node.labels {
            let trimmed = label.trimmingCharacters(in: .whitespaces)
            if let m = trimmed.wholeMatch(of: labelPattern) {
                // The button names the action it would take: "Unmute" means muted now.
                return m.1 != nil ? .muted : .unmuted
            }
            if byID {
                let lower = trimmed.lowercased()
                if lower.hasPrefix("unmute") { return .muted }
                if lower.hasPrefix("mute") { return .unmuted }
            }
        }
        return nil
    }
}

/// Thin read-only wrapper over an AXUIElement.
struct AXNode: AXLabelled {
    let element: AXUIElement

    init(_ element: AXUIElement) { self.element = element }

    func string(_ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    var role: String? { string(kAXRoleAttribute) }
    var domIdentifier: String? { string("AXDOMIdentifier") }
    var labels: [String] {
        [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute]
            .compactMap { string($0) }
            .filter { !$0.isEmpty }
    }

    var children: [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    var summary: String {
        var parts = [role ?? "?"]
        if let id = domIdentifier, !id.isEmpty { parts.append("id=\(id)") }
        parts += labels.map { "\"\($0)\"" }
        return parts.joined(separator: " ")
    }
}
