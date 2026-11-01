# PTZ Local for iPad

Native iPad controller for Sony SRG-300SE. It sends Sony VISCA-over-IP UDP directly to the camera. The Mac is needed to build/install, then can be turned off. Targets iPadOS 16.0 and later; physical compatibility with the user's iPadOS 16.6 device remains unverified.

## Install on the iPad

1. Open `PTZDirect.xcodeproj` in `~/Applications/Xcode.app` (Xcode 14.2).
2. Connect and unlock the iPad by USB. Accept Trust prompts. Enable Developer Mode on the iPad if requested (Settings → Privacy & Security → Developer Mode).
3. In Xcode Settings → Accounts, add your Apple account. Select the PTZDirect target → Signing & Capabilities → choose your Personal Team or development team. Automatic signing is enabled. If the bundle identifier is unavailable, change `com.hope.ptzlocal` to a unique identifier.
4. Select your connected iPad as the run destination and click Run (⌘R). Follow any device trust or developer certificate prompts.
5. Join the camera's local network on the iPad. Enter the camera's private IPv4 address; the default UDP port is 52381. Turn Live control ON and allow Local Network access. If the permission prompt interrupts enabling, turn Live OFF then ON again after allowing access.

No valid signing identities were available during development, so signing and USB installation were not performed. Xcode 14.2 has bundled device support through 16.1 on this Mac; connecting the actual iPad is needed to determine whether Xcode can prepare the 16.6 device. If Xcode says the device OS is unsupported, record the exact error; an unsigned build does not establish installation compatibility.

Local-network permission: https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy

## Controls

- Drag the joystick; distance controls speed. Release or touch cancellation sends stops. Movement slider: 1–24, tilt capped at 23.
- Hold Wide/Tele; release to stop. Separate zoom speed: 0–7 (0 is slow movement).
- Six preset buttons recall camera positions. Tap `⋯` to rename or save; saving requires overwrite confirmation. Labels/settings persist on the iPad, independently of the desktop controller.
- Live starts OFF. ON sends the Sony sequence reset without waiting for acknowledgements. OFF sends both axis stops and retries for 800 ms, blocking new motion immediately.
- STOP ALL sends both stops. Switching active axes stops the previous motion. App interruption/backgrounding disables Live, sends final stops using a short background task, and requires manual re-enabling. Rotation ends held motion.
- The UI refreshes held motion every 180 ms. A separate serial UDP queue checks for missing refreshes and stops after 750 ms. Stops retry for 800 ms, unless a new action starts. Preset recalls cancel these retries so the app does not interrupt camera preset travel.

“Commands enabled” and “sent” do not confirm camera execution. UDP stops are best effort during network loss or process termination. Use one controller during initial testing because sequence resets may interfere with other controllers. There is no video feed or discovery.

## Checks

Run `./check.command` for 21 deterministic native checks of packet formats, header byte order, limits, addresses, reset numbering, Live gating, watchdog, axis switching, release stops, retry cancellation, presets, and final OFF retries. These use an injected packet sink/clock and do not send to the camera.

Unsigned device build:

```sh
DEVELOPER_DIR="$HOME/Applications/Xcode.app/Contents/Developer" xcodebuild \
  -project PTZDirect.xcodeproj -scheme PTZDirect -sdk iphoneos \
  -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Validated on this Mac: unsigned arm64 device build and native checks. Simulator launch, signing, installation, real touch events, and camera behavior have not been validated.

Before relying on the app, test against the camera: repeated app restarts; joystick inside/outside release; both zoom directions; Stop all on each axis; preset save/recall; speed extremes; backgrounding while moving; Wi-Fi loss/reconnect; and enabling after a denied/allowed Local Network prompt. Observe physical camera stopping rather than relying on the status label.
