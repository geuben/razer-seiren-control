# razer-seiren-control

Makes the mute button on a **Razer Seiren V3 Mini** drive the on-screen mute in
**Google Meet** (Chrome) and **Microsoft Teams** on macOS — without Razer Synapse.

## How it works

The mic already mutes itself in hardware (it sends digital silence), and it
reports every button press over its USB HID interface as vendor input report 5:
`05 11 01 …` = muted, `05 11 00 …` = unmuted. No Synapse handshake is needed and
reading it needs no macOS permission. macOS just has nothing listening for it.

`seiren-mute` is a small background agent that listens for that report and:

- on a button press, sets Meet and Teams to the mic's state;
- while the mic is muted, re-mutes any app that gets unmuted (on-screen click,
  newly joined call) every 2 s;
- never unmutes an app except on an unmute press, so any failure leaves you muted.

| App | Mechanism | Needs |
|---|---|---|
| Meet | Chrome AppleScript `execute javascript`: reads/clicks Meet's mic button | Chrome: View → Developer → Allow JavaScript from Apple Events; Automation permission |
| Teams | Accessibility API: finds the toolbar mic button, reads Mute/Unmute, `AXPress` | Accessibility permission |

Neither needs the app in front, and neither sends keystrokes.

## Install

```sh
./scripts/build-release.sh          # → dist/SeirenMute.zip (universal)
```

Copy the zip to the target Mac, unzip, then:

```sh
./install.sh
```

This creates a self-signed "SeirenMute Local Signing" identity on first run
(macOS asks for your login password to trust it), signs the app with it,
installs it to `~/Applications` and starts it at login. Permissions are tied to
that identity, so re-running `install.sh` to update keeps them.

Logs: `~/Library/Logs/SeirenMute.log`

## Diagnostics

Run through `seirenctl` so macOS applies the app's permissions, not Terminal's:

```sh
./seirenctl check       # permission status (and prompts)
./seirenctl status      # what Meet and Teams currently report
./seirenctl dump-teams  # Teams' accessibility buttons, to tune matching
./seirenctl monitor     # raw HID reports from the mic
```

## Status

Early. The HID protocol is confirmed on hardware; the Meet and Teams button
matching (English UI labels) is not yet verified against live calls.

## Development

```sh
swift build
swift test
```
