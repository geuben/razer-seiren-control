/// What a meeting app currently shows for its own mic button.
public enum AppMuteState: Equatable, Sendable {
    case notInCall
    case muted
    case unmuted
}

/// A meeting app whose on-screen mute can be read and set.
public protocol MuteTarget: AnyObject {
    var name: String { get }
    func currentState() throws -> AppMuteState
    /// Flips the app's mic button. Only called when the state differs.
    func toggle() throws
    /// Called before acting on a button press, so cached "no call" results
    /// can be dropped.
    func prepareForUserAction()
}

extension MuteTarget {
    public func prepareForUserAction() {}
}

/// Keeps meeting apps in line with the mic's hardware mute.
///
/// The hardware mute is authoritative: while it is on, the mic sends digital
/// silence no matter what the app shows. So:
/// - a button press sets every in-call app to the mic's new state;
/// - while the mic is muted, `reconcile()` re-mutes any app that got unmuted
///   (e.g. a click on screen, or joining a new call);
/// - nothing ever unmutes an app except an explicit unmute press. A failure
///   anywhere leaves people muted rather than live.
public final class MuteSync {
    public private(set) var micMuted: Bool?
    private let targets: [MuteTarget]
    private let log: (String) -> Void
    /// Last error logged per target, so a persistent failure is logged once.
    private var lastError: [ObjectIdentifier: String] = [:]

    public init(targets: [MuteTarget], log: @escaping (String) -> Void = { _ in }) {
        self.targets = targets
        self.log = log
    }

    /// The mic reported a state at startup; adopt it without touching apps
    /// until the next reconcile.
    public func seed(micMuted: Bool) {
        self.micMuted = micMuted
    }

    /// The mute button was pressed.
    public func micChanged(muted: Bool) {
        micMuted = muted
        log("mic \(muted ? "muted" : "unmuted")")
        for target in targets {
            target.prepareForUserAction()
            apply(muted: muted, to: target, reason: "button")
        }
    }

    /// Periodic check. Only enforces mute; never unmutes.
    public func reconcile() {
        guard micMuted == true else { return }
        for target in targets {
            apply(muted: true, to: target, reason: "reconcile")
        }
    }

    private func apply(muted: Bool, to target: MuteTarget, reason: String) {
        do {
            let state = try target.currentState()
            let wanted: AppMuteState = muted ? .muted : .unmuted
            guard state != .notInCall, state != wanted else { return }
            try target.toggle()
            lastError[ObjectIdentifier(target)] = nil
            log("\(target.name): \(muted ? "muted" : "unmuted") (\(reason))")
        } catch {
            let message = "\(error)"
            if lastError.updateValue(message, forKey: ObjectIdentifier(target)) != message {
                log("\(target.name): \(message)")
            }
        }
    }
}
