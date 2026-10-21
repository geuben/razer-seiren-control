import AppKit

/// Google Meet in Chrome, driven through Chrome's AppleScript `execute javascript`.
///
/// Reads and clicks Meet's own mic button, so the on-screen state is the
/// source of truth and Chrome never needs focus. Requires, in Chrome,
/// View → Developer → Allow JavaScript from Apple Events, plus the macOS
/// Automation permission for this app to control Chrome.
public final class MeetChromeTarget: MuteTarget {
    public let name = "Meet"
    static let chromeBundleID = "com.google.Chrome"

    /// Chrome tab id of the Meet call found by the last `currentState()`.
    private var activeTabID: Int?

    public init() {}

    public func currentState() throws -> AppMuteState {
        activeTabID = nil
        guard Self.isChromeRunning else { return .notInCall }
        let rows = try runAppleScript(Self.scanScript)
        // Each row is "<tab id> <none|muted|unmuted>"; first tab in a call wins.
        for row in rows {
            let parts = row.split(separator: " ")
            guard parts.count == 2, let id = Int(parts[0]),
                  let state = MeetButtonState(rawValue: String(parts[1])) else { continue }
            if let appState = state.appState {
                activeTabID = id
                return appState
            }
        }
        return .notInCall
    }

    public func toggle() throws {
        guard let id = activeTabID else { return }
        _ = try runAppleScript(Self.toggleScript(tabID: id))
    }

    public static var isChromeRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: chromeBundleID).isEmpty
    }

    // MARK: - Scripts

    /// Finds Meet's mic toggle and reports or clicks it. Meet marks its mic
    /// and camera toggles with `data-is-muted`; the aria-label tells them apart
    /// ("Turn off microphone (⌘ + d)"). Assumes an English Meet UI.
    static let pageJS = """
    (function (action) {
      var buttons = document.querySelectorAll('[data-is-muted]');
      for (var i = 0; i < buttons.length; i++) {
        var b = buttons[i];
        var label = (b.getAttribute('aria-label') || '') + ' ' + (b.getAttribute('data-tooltip') || '');
        if (!/microphone/i.test(label)) continue;
        if (action === 'toggle') { b.click(); return 'clicked'; }
        return b.getAttribute('data-is-muted') === 'true' ? 'muted' : 'unmuted';
      }
      return 'none';
    })
    """

    static var scanScript: String {
        """
        set out to {}
        tell application id "\(chromeBundleID)"
          repeat with w in windows
            repeat with t in tabs of w
              if URL of t starts with "https://meet.google.com/" then
                set end of out to ((id of t as text) & " " & (execute t javascript "\(appleScriptEscaped(pageJS + "('read')"))"))
              end if
            end repeat
          end repeat
        end tell
        return out
        """
    }

    static func toggleScript(tabID: Int) -> String {
        """
        tell application id "\(chromeBundleID)"
          repeat with w in windows
            repeat with t in tabs of w
              if id of t is \(tabID) then return execute t javascript "\(appleScriptEscaped(pageJS + "('toggle')"))"
            end repeat
          end repeat
        end tell
        return "gone"
        """
    }

    static func appleScriptEscaped(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}

enum MeetButtonState: String {
    case none, muted, unmuted

    var appState: AppMuteState? {
        switch self {
        case .none: nil
        case .muted: .muted
        case .unmuted: .unmuted
        }
    }
}

public struct AppleScriptError: Error, CustomStringConvertible {
    public let number: Int
    public let message: String

    public var description: String {
        switch number {
        case -1743:
            "not allowed to control Chrome — allow it in System Settings → Privacy & Security → Automation"
        case _ where message.localizedCaseInsensitiveContains("JavaScript through AppleScript is turned off"):
            "Chrome blocks scripting — enable View → Developer → Allow JavaScript from Apple Events"
        default:
            "AppleScript error \(number): \(message)"
        }
    }
}

/// Runs AppleScript source and returns the result as a list of strings
/// (a single value becomes a one-element list).
func runAppleScript(_ source: String) throws -> [String] {
    guard let script = NSAppleScript(source: source) else {
        throw AppleScriptError(number: 0, message: "could not compile script")
    }
    var errorInfo: NSDictionary?
    let result = script.executeAndReturnError(&errorInfo)
    if let errorInfo {
        throw AppleScriptError(
            number: errorInfo[NSAppleScript.errorNumber] as? Int ?? 0,
            message: errorInfo[NSAppleScript.errorMessage] as? String ?? "unknown")
    }
    guard result.numberOfItems > 0 else { return result.stringValue.map { [$0] } ?? [] }
    return (1...result.numberOfItems).compactMap { result.atIndex($0)?.stringValue }
}
