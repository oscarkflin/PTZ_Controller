# PTZ controller learnings and iPad handoff

Last updated: 2026-10-18. This records the working desktop design, user preferences, observed failures, and remaining verification before building the iPad app.

## Current baseline

- Camera: Sony IPELA SRG-300SE. Camera address and personal preset names stay in ignored local files, not this document.
- Application: Python standard-library HTTP service, HTML/CSS/JavaScript interface, and a double-click macOS launcher. No pip dependencies.
- Control path: browser → Python service on Mac → camera over UDP. iPad Safari uses the same service over the LAN; the Mac must remain running.
- This is an independent implementation. The Android source from `oscarkflin/PTZ_Controller` has not been retrieved or compared, despite the user reporting that the Android app works well.
- The user reported the controller working after the VISCA session-reset correction. The latest expanded speed range passed automated checks; physical maximum-speed testing has not been recorded.

## Product decisions to preserve

1. Pan/tilt uses a joystick. Greater deflection increases speed up to the movement slider setting. Current direction selection is eight-way, with proportional overall speed; it does not yet provide independent analog speed per axis.
2. Zoom is **hold to move, release to stop**. An earlier request for steps was superseded by this preference. Do not restore step zoom by default.
3. Movement speed is 1–24. Tilt is capped internally at 23. Zoom has a separate 0–7 slider; zero is its slowest moving speed, not stop. Both sliders currently default to 3.
4. There is no Home button. Presets provide useful positions instead.
5. Presets have editable names within two sets. Each starts with six buttons; Add preset allocates the next unused slot, up to 16 total, and persists the mapping in ignored preset-layout.json. Adding a button does not send camera commands or shift existing slots. The current VISCA memory implementation is limited to 16 slots; using the camera’s additional network-only positions would need separate protocol work. Initial assignments: Sunday Service uses camera slots 1–6; Sonlight uses slots 7–12. Existing presets and labels remain in Sunday Service. Each browser remembers its selected set and sends it explicitly with save/recall/rename; selecting a set sends no camera command. Names persist on the Mac and load on both browsers. Renaming changes only the app label; saving a position changes camera memory and requires confirmation, including replacement of existing positions in Sonlight's camera slots. No automatic position copying occurs.
6. **Live control ON/OFF** replaces Apply/check connection. ON allows commands immediately after sending a sequence reset. It does not wait for a camera reply. OFF sends final stops and then blocks commands at the server.
7. Live control starts OFF after a server restart and is shared by Mac and iPad. A browser polls its state every two seconds. ON means commands are allowed, not that camera connectivity has been verified.
8. Do not make movement, release-stop, or presets depend on acknowledgement responses. The user explicitly requested this.

## Sony VISCA details

Sony documents VISCA-over-IP support for SRG-300SE firmware 2.0+ with the VISCA interface set to IP. Verify the actual camera configuration when troubleshooting.

Transport uses UDP port 52381. Sony command packets contain an eight-byte network-order header followed by the VISCA payload:

```text
uint16 payload_type | uint16 payload_length | uint32 sequence | payload
```

Normal command type is `0x0100`; inquiry type is `0x0110`. Sequence reset is a control packet, not a camera movement:

```text
02 00 00 01 00 00 00 00 01
```

The current app sends this reset when Live control turns ON, resets its counter to zero, and numbers the next command 1. It does not wait for reset acknowledgement. Avoid competing controllers during initial testing because sequence resets may interfere with another controller.

| Operation | VISCA payload | Notes |
| --- | --- | --- |
| Pan/tilt | `81 01 06 01 VV WW DD EE FF` | Pan `VV`: 1–24; tilt `WW`: 1–23 |
| Pan/tilt stop | `81 01 06 01 01 01 03 03 FF` | Stop direction for both axes |
| Zoom tele | `81 01 04 07 2p FF` | `p`: 0–7 |
| Zoom wide | `81 01 04 07 3p FF` | `p`: 0–7 |
| Zoom stop | `81 01 04 07 00 FF` | Separate from zoom speed zero |
| Save preset | `81 01 04 3F 01 pp FF` | Visible preset 1 uses memory `00` |
| Recall preset | `81 01 04 3F 02 pp FF` | Visible presets 1–6 map to `00`–`05` |

These are protocol settings, not degrees per second. Do not assume a linear relationship between speed values and physical speed. Sony also exposes a SlowPanTilt mode; the app does not currently inspect or change it.

Sources:

- [SRG-300SE/301SE/201SE technical manual](https://pro.sony/s3/2019/01/16022358/C092100121.pdf): printed pages 22–24 for zoom, memory, and movement commands.
- [Sony firmware/setup notes](https://www.sony.jp/remote-camera/support/download/srg-300se/version_up.html).
- [Sony VISCA-over-IP command-list reference](https://pro.sony/s3/2022/09/14131603/VISCA-Command-List-Version-2.00.pdf): header/control protocol reference for a different Sony model; do not transfer model-specific commands without checking SRG documentation.

## Failures and what changed

### Controls stopped after restarting

The old code restarted its local sequence counter without resetting the camera-side command session. This was a plausible protocol failure, not a diagnosis established by packet capture. Adding a sequence reset on Live enable was followed by the user's report that the controller looked good. Preserve this behavior and verify it across repeated app restarts.

### Zoom or joystick continued after release

Browser events and network requests must be considered together:

- Use pointer capture and handle release, cancellation, lost capture, and window blur.
- Joystick release is also caught at window level. A mouse move with no button pressed ends the gesture if a release event was missed.
- Clear held state and heartbeat timers before sending stop.
- Release-stop bypasses queued commands. Each browser assigns a client ID and increasing command order; the server discards older requests that arrive after a newer stop.
- Prioritize stopping the last active axis, but attempt both pan/tilt-stop and zoom-stop even if one send fails.
- Stop retries alternate axes for 800 ms while live remains enabled, unless a new command cancels the retry window.
- Held controls send updates about every 180 ms. A server watchdog checks every 100 ms and initiates stop after 750 ms without motion updates.

The repeated user reports of release and Stop all failures show that syntax checks and mocked event tests were insufficient. None of these measures guarantees UDP delivery during disconnection. Distinguish a packet sent from a camera motion confirmed stopped.

### Presets failed

The implemented memory numbering matches Sony's manual. The exact original failure was not conclusively isolated. Acknowledgement waiting was tried and later removed per user preference. Do not claim that preset reliability or Android parity is proven by byte-format tests alone.

## Validation and limitations

- Python checks cover command bytes, speed limits, session reset, live gating, watchdog behavior, delayed movement after stop, stop retry ordering, and preset-name persistence.
- JavaScriptCore checks cover zoom release/cancellation, joystick outside release/blur, and independent movement/zoom speed selection.
- Real HTTP/UDP integration tests are present but could not run inside this session because socket access is restricted. Do not describe them as passing.
- This session cannot directly reach the camera, enumerate simulator services reliably, or fetch GitHub. User-launched Terminal helpers run outside these restrictions.
- No live video, discovery, autofocus, or ONVIF support is implemented.
- Local web access currently has no user login or transport encryption. There is no arbitration between multiple active operators beyond shared live state and per-browser ordering.
- Legacy inquiry/absolute-step helpers remain in the backend but are not the current zoom UI path. Before porting, separate required behavior from unused experiments.

## Before the native iPad app

- Mac: Intel MacBook Pro with macOS Monterey 12.7.6. Xcode 14.2 is extracted at `~/Applications/Xcode.app`; the user reached its welcome screen and the iOS 16.2 SDK is present.
- iPad: iPadOS 16.6. Successful signing, installing, debugging, and physical-device compatibility have not been recorded. Do not infer compatibility solely from the SDK version.
- The last observed global `xcode-select` path was still `/Library/Developer/CommandLineTools`. Per-command `DEVELOPER_DIR` can select Xcode; verify the global choice before native builds.
- Decide whether the native app should send UDP directly to the camera, removing the Mac dependency, or act as a client of the existing Python service. The current browser version is the latter; a native interface alone does not remove the Mac dependency.
- For direct control, verify iPad local-network permissions, UDP lifecycle, sequence reset, touch cancellation, backgrounding, and reconnection on real hardware.
- Carry forward separate movement/zoom speeds, named presets, no Home button, and the simple Live toggle. Do not add acknowledgement-based movement gating.
- Obtain and inspect the Android source before claiming matching behavior. Compare destination port, framing, reset/sequence handling, preset indices, repeat timing, and stop packets against that working implementation.
- Physical acceptance checks: repeated restarts; hold/release both zoom directions; release joystick inside/outside; Stop all during each axis; background app while moving; save/recall known presets; speed extremes; network loss/reconnect. Record observed results separately from automated tests.

## Repository handoff

Local commit `985125f` was pushed to `origin/python-local-controller`. A helper to merge into GitHub main was prepared, but the merge has not been independently verified in this session. At the last local check, main still tracked that Python branch. Expanded speed controls and this document are local uncommitted changes. Check actual branch state before the next commit or push; do not run an older merge helper assuming the working tree is clean.

## Native iPad implementation — 2026-10-18

A standalone UIKit app now exists in `ipad/PTZDirect.xcodeproj`; it uses direct UDP rather than the Mac service. See `ipad/README.md` for installation and verification. An unsigned arm64 iOS build succeeded using Xcode 14.2, and 21 native protocol/motion checks passed with an injected packet sink and clock. No valid signing identity is configured. Installation on iPadOS 16.6, touch behavior, Local Network permission, and real camera behavior remain unverified. Current bundled device support directories end at 16.1; verify device preparation in Xcode with the actual iPad. Preset labels are stored independently on the iPad.

## Preset transition speed — 2026-10-25

Added optional shared session-only CGI recall speed (1–24), separate from joystick speed. Login stays in process memory, bound to the configured camera host; no credentials are written to disk or returned by state API. Default recalls remain VISCA. Custom recalls convert VISCA memory index to CGI slot by adding one, set `PresetCall=slot,speed`, and support Digest/Basic auth with camera Referer. No fallback to fast VISCA after an error. HTTP executes outside the control lock; serialized CGI requests check generation before dispatch. Stop/OFF supersede pending recalls and send another stop after stale in-flight recalls return. Five new mocked tests and 13 existing socket-free tests passed. Actual camera authentication, transition speed, and Stop behavior remain unverified.

## Confirmed slow preset path — 2026-10-25

User tested the direct helper and confirmed speed 2 is slower, with no username/password required on this camera. Website recalls now always use that same `camera_http.recall` path for live Sony mode, default speed 2 and anonymous HTTP. Slider speed travels with the recall, eliminating separate apply-request failures. State advertises `preset_recall_transport=http-speed`; updated browser blocks obsolete backends instead of fast fallback. Ordinary camera preset recall is no longer used in Sony mode. Physical integrated website verification pending.
