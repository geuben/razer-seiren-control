import Testing
@testable import SeirenMuteCore

final class FakeTarget: MuteTarget {
    let name = "fake"
    var state: AppMuteState
    var failReads = false
    private(set) var toggles = 0

    init(_ state: AppMuteState) { self.state = state }

    struct ReadFailed: Error {}

    func currentState() throws -> AppMuteState {
        if failReads { throw ReadFailed() }
        return state
    }

    func toggle() throws {
        toggles += 1
        switch state {
        case .muted: state = .unmuted
        case .unmuted: state = .muted
        case .notInCall: break
        }
    }
}

@Suite struct MuteSyncTests {
    @Test func buttonMuteMutesAnUnmutedApp() {
        let app = FakeTarget(.unmuted)
        MuteSync(targets: [app]).micChanged(muted: true)
        #expect(app.state == .muted)
    }

    @Test func buttonUnmuteUnmutesAMutedApp() {
        let app = FakeTarget(.muted)
        MuteSync(targets: [app]).micChanged(muted: false)
        #expect(app.state == .unmuted)
    }

    @Test func buttonLeavesAnAppAlreadyInTheRightStateAlone() {
        let app = FakeTarget(.muted)
        MuteSync(targets: [app]).micChanged(muted: true)
        #expect(app.toggles == 0)
    }

    @Test func appsNotInACallAreNeverToggled() {
        let app = FakeTarget(.notInCall)
        let sync = MuteSync(targets: [app])
        sync.micChanged(muted: true)
        sync.reconcile()
        #expect(app.toggles == 0)
    }

    @Test func reconcileReMutesAnAppUnmutedOnScreenWhileMicIsMuted() {
        let app = FakeTarget(.muted)
        let sync = MuteSync(targets: [app])
        sync.micChanged(muted: true)
        app.state = .unmuted  // user clicked unmute on screen
        sync.reconcile()
        #expect(app.state == .muted)
    }

    @Test func reconcileNeverUnmutesAnAppMutedOnScreenWhileMicIsLive() {
        let app = FakeTarget(.unmuted)
        let sync = MuteSync(targets: [app])
        sync.micChanged(muted: false)
        app.state = .muted  // user muted on screen
        sync.reconcile()
        #expect(app.state == .muted)
    }

    @Test func reconcileDoesNothingBeforeTheMicStateIsKnown() {
        let app = FakeTarget(.unmuted)
        MuteSync(targets: [app]).reconcile()
        #expect(app.toggles == 0)
    }

    @Test func seededMutedStateIsEnforcedOnReconcile() {
        let app = FakeTarget(.unmuted)
        let sync = MuteSync(targets: [app])
        sync.seed(micMuted: true)
        #expect(app.toggles == 0)
        sync.reconcile()
        #expect(app.state == .muted)
    }

    @Test func oneFailingAppDoesNotStopTheOthers() {
        let broken = FakeTarget(.unmuted)
        broken.failReads = true
        let working = FakeTarget(.unmuted)
        var logged: [String] = []
        MuteSync(targets: [broken, working], log: { logged.append($0) }).micChanged(muted: true)
        #expect(working.state == .muted)
        #expect(logged.contains { $0.contains("ReadFailed") })
    }
}

@Suite struct MicReportTests {
    @Test func decodesMutedReport() {
        #expect(MicReport.muteState(reportID: 5, bytes: [0x05, 0x11, 0x01] + Array(repeating: 0, count: 13)) == true)
    }

    @Test func decodesUnmutedReport() {
        #expect(MicReport.muteState(reportID: 5, bytes: [0x05, 0x11, 0x00] + Array(repeating: 0, count: 13)) == false)
    }

    @Test func ignoresOtherReportIDs() {
        #expect(MicReport.muteState(reportID: 7, bytes: [0x07, 0x11, 0x01]) == nil)
    }

    @Test func ignoresOtherTagsAndUnknownValues() {
        #expect(MicReport.muteState(reportID: 5, bytes: [0x05, 0x12, 0x01]) == nil)
        #expect(MicReport.muteState(reportID: 5, bytes: [0x05, 0x11, 0x02]) == nil)
    }

    @Test func ignoresTruncatedReports() {
        #expect(MicReport.muteState(reportID: 5, bytes: [0x05, 0x11]) == nil)
    }
}
