import AppKit
import ApplicationServices
import IOKit.hid
import SeirenMuteCore

let usage = """
usage: seiren-mute <command>

  run          sync the mic's mute button to Meet (Chrome) and Teams
  monitor      print raw HID reports from the mic
  status       show what Meet and Teams currently report
  dump-teams   list Teams' accessibility buttons (for tuning matching)
  check        check (and request) the permissions `run` needs
"""

let timestamp: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    return f
}()

func log(_ message: String) {
    print("\(timestamp.string(from: Date())) \(message)")
    fflush(stdout)
}

func startMonitor(_ monitor: MicMonitor) {
    let result = monitor.start()
    if result != kIOReturnSuccess {
        log(String(format: "could not open mic HID interface (IOReturn 0x%08x)", result))
    }
}

/// Returns whether Accessibility is granted, showing the system prompt if not.
func requestAccessibility() -> Bool {
    // The literal value of kAXTrustedCheckOptionPrompt.
    AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
}

let reconcileInterval: TimeInterval = 2

func run() -> Never {
    // Ask once at startup so the system prompt appears, rather than failing
    // silently on the first button press.
    if !requestAccessibility() {
        log("Accessibility not granted yet; Teams sync is off until it is")
    }
    let meet = MeetChromeTarget()
    if MeetChromeTarget.isChromeRunning {
        // The first Apple Event to Chrome raises the Automation prompt; do it now.
        do { _ = try meet.currentState() } catch { log("Meet: \(error)") }
    }

    let sync = MuteSync(targets: [meet, TeamsAXTarget()], log: log)
    let monitor = MicMonitor()
    monitor.onMuteChange = sync.micChanged(muted:)
    monitor.onConnectionChange = { log("mic \($0 ? "connected" : "disconnected")") }
    startMonitor(monitor)

    Timer.scheduledTimer(withTimeInterval: reconcileInterval, repeats: true) { _ in sync.reconcile() }
    log("running")
    withExtendedLifetime(monitor) { CFRunLoopRun() }
    exit(0)
}

func monitorReports() -> Never {
    let monitor = MicMonitor()
    monitor.onRawReport = { id, bytes in
        log("report \(id): " + bytes.map { String(format: "%02x", $0) }.joined(separator: " "))
    }
    monitor.onMuteChange = { log("  -> mic \($0 ? "muted" : "unmuted")") }
    monitor.onConnectionChange = { log("mic \($0 ? "connected" : "disconnected")") }
    startMonitor(monitor)
    log("listening; press the mute button (ctrl-c to stop)")
    withExtendedLifetime(monitor) { CFRunLoopRun() }
    exit(0)
}

func status() {
    for target: MuteTarget in [MeetChromeTarget(), TeamsAXTarget()] {
        do {
            print("\(target.name): \(try target.currentState())")
        } catch {
            print("\(target.name): \(error)")
        }
    }
}

func check() {
    let trusted = requestAccessibility()
    print("Accessibility (Teams): \(trusted ? "granted" : "NOT granted — approve the prompt or add this app in Privacy & Security → Accessibility")")
    if MeetChromeTarget.isChromeRunning {
        // Any Apple Event to Chrome triggers the Automation prompt on first use.
        do {
            _ = try MeetChromeTarget().currentState()
            print("Chrome scripting (Meet): ok")
        } catch {
            print("Chrome scripting (Meet): \(error)")
        }
    } else {
        print("Chrome scripting (Meet): Chrome not running — start it and re-run check")
    }
}

switch CommandLine.arguments.dropFirst().first {
case "run": run()
case "monitor": monitorReports()
case "status": status()
case "dump-teams":
    do { try TeamsAXTarget.dumpButtons().forEach { print($0) } } catch { print(error); exit(1) }
case "check": check()
default:
    print(usage)
    exit(2)
}
