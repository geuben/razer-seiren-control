import Testing
@testable import SeirenMuteCore

struct FakeNode: AXLabelled {
    var role: String? = "AXButton"
    var domIdentifier: String? = nil
    var labels: [String]
}

@Suite struct TeamsMicButtonTests {
    @Test(arguments: ["Mute", "Mute mic", "Mute microphone", "Mute (⇧ ⌘ M)", "mute (Cmd+Shift+M)"])
    func muteLabelMeansCurrentlyUnmuted(label: String) {
        #expect(TeamsMicButton.state(of: FakeNode(labels: [label])) == .unmuted)
    }

    @Test(arguments: ["Unmute", "Unmute mic", "Unmute (⇧ ⌘ M)"])
    func unmuteLabelMeansCurrentlyMuted(label: String) {
        #expect(TeamsMicButton.state(of: FakeNode(labels: [label])) == .muted)
    }

    @Test(arguments: ["Mute Alex Smith", "Mute all", "Mute participant", "Muted", "Microphone settings", "Camera"])
    func otherButtonsDoNotMatch(label: String) {
        #expect(TeamsMicButton.state(of: FakeNode(labels: [label])) == nil)
    }

    @Test func domIdentifierAllowsLooserLabels() {
        let node = FakeNode(domIdentifier: "microphone-button", labels: ["Unmute your microphone"])
        #expect(TeamsMicButton.state(of: node) == .muted)
    }

    @Test func toggleButtonRolesCount() {
        #expect(TeamsMicButton.state(of: FakeNode(role: "AXCheckBox", labels: ["Mute"])) == .unmuted)
    }

    @Test func nonButtonRolesNeverMatch() {
        #expect(TeamsMicButton.state(of: FakeNode(role: "AXStaticText", labels: ["Mute"])) == nil)
    }

    @Test func laterLabelsAreCheckedWhenTheFirstDoesNotMatch() {
        #expect(TeamsMicButton.state(of: FakeNode(labels: ["Mic", "Unmute (⇧ ⌘ M)"])) == .muted)
    }
}
