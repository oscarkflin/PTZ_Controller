# PTZ Local

Independent Python + local web controller for a Sony SRG-300SE. This is not a port of oscarkflin/PTZ_Controller: that source was unavailable for inspection.

See [LEARNINGS.md](LEARNINGS.md) for protocol details, troubleshooting lessons, user preferences, and the native iPad handoff.

## Start

Double-click **PTZ Local.app** on the Desktop for automatic startup and browser opening. Reopening it reuses an existing controller. The server keeps running when the browser closes. Logs are in `~/Library/Logs/PTZ Local/server.log`. This launcher uses the Python installation already on this Mac; keep `~/PTZ-Local` in place.

Double-click **Start PTZ Local.command**, or run:

```sh
cd ~/PTZ-Local
python3 server.py --host 0.0.0.0
```

Open http://localhost:8765 on the Mac. On an iPad on the same network, open `http://<Mac Wi-Fi IP>:8765`. Find that IP in System Preferences → Network, or the launcher output. Allow incoming Python connections if macOS asks. Keep the Mac awake and the Terminal window open. Control-C stops the service.

The launcher allows access from the local network, without login or encryption. Use a trusted LAN; do not forward its port to the Internet. For Mac-only use, `python3 server.py` binds to loopback. There are no pip dependencies, cloud services, or Xcode requirements.

## Camera setup

Live control starts OFF. Select **Sony VISCA over IP**, enter the camera's private IPv4 address, and turn Live control ON. The default UDP port is 52381 with Sony's eight-byte packet header. Settings persist in `camera.json`.

Sony's SRG-300SE requires firmware 2.0+ and its VISCA interface set to IP:
https://www.sony.jp/remote-camera/support/download/srg-300se/version_up.html

Pan/tilt joystick, variable-speed zoom, and six preset slots are implemented. Drag the joystick farther from center for higher speed, up to the movement speed slider setting (1–24, with tilt capped at 23); release to stop. Keyboard arrows also control movement. UI presets 1–6 correspond to VISCA memory indices 0–5. Use Rename under a preset to set its label (40 characters maximum; blank restores the default). Labels persist in preset-names.json on the Mac and load on both Mac and iPad; renaming does not change camera memory. Saving a position requires confirmation and overwrites the selected camera preset. Zoom has its own speed slider (0–7; 0 is the slowest moving speed). Hold Wide or Tele to zoom continuously; release to stop. Holding +/− on the keyboard does the same. Pointer cancellation, lost capture, and window blur also stop held motion. Release-stop bypasses queued requests; browser command numbers let the server reject older motion that arrives afterward. Stop prioritizes the active axis and attempts both pan/tilt and zoom. Stop retries alternate axes over 800 ms unless a new command starts. No stop waits for camera acknowledgements. The server watchdog stops motion if heartbeat updates cease. Keyboard arrows and +/− work when focus is outside form controls. Space stops motion. A server watchdog sends stop after 750 ms without a held-motion refresh.

**Live control** starts OFF on every server launch. While OFF, the server blocks camera commands from every browser; preset renaming remains available. Enter connection settings and turn the switch ON to save them and allow commands immediately. Enabling sends Sony’s sequence-reset packet before starting commands at sequence 1, to handle app restarts. It does not require a connection inquiry or acknowledgement. Turning OFF sends final stop commands, then blocks further camera commands. The switch is shared between Mac and iPad, and other pages refresh its state every two seconds. This is a command gate, not continuous camera connectivity monitoring. Settings can only be edited while OFF.

Joystick, held zoom, stop, and preset commands do not wait for camera replies. Sent means the packet was handed to the network; it does not confirm execution. Real-camera testing is still required. Stop delivery is best effort during network loss. No live video, ONVIF, discovery, or autofocus is included.


## Checks

### Preset sets

Choose **Sunday Service** or **Sonlight** above the preset buttons. Use **+ Add preset** to extend the selected set. The current VISCA memory command supports 16 slots total across both sets; the initial twelve leave four more to allocate. Slot assignments persist in ignored `preset-layout.json` and appear on other browsers within two seconds. Adding does not save a camera position; use Save current position to configure the new slot. New slots may contain positions previously saved by another controller. Sunday Service uses camera slots 1–6, preserving existing presets and labels. Sonlight initially uses camera slots 7–12, with separate positions and labels. Added presets use the next unassigned slot (initially 13–16); original assignments never shift. Switching sets does not move the camera or save anything. Each browser remembers its own selection; every save/recall explicitly includes its set.

To configure Sonlight, select it, move the camera, enable "Save current position", and tap a preset. Confirming replaces that camera slot, including any position previously stored in slots 7–12 by another controller. Rename only changes the label. Positions remain stored on the camera; labels remain stored on the Mac. No positions are copied automatically between sets.

### Test commands

```sh
python3 -m unittest discover -s tests -v
```

## Standalone native iPad app

The native app in [ipad/](ipad/README.md) sends Sony VISCA-over-IP commands directly to the camera, removing the Mac from the control path. Open `ipad/PTZDirect.xcodeproj` to build/install. It includes joystick, independent speeds, six named presets, Live toggle, release stops, watchdog, and lifecycle stops. Signing and real iPad/camera acceptance testing remain required.

The controller now shows **Open on iPad Safari** above the controls, with the Mac’s detected LAN address(es). Addresses refresh automatically as the network changes. The app launcher also saves the current links to `~/Library/Logs/PTZ Local/iPad Safari Address.txt`. Reopen the Desktop app after this update so the server reloads.

## Camera reboot access

The Connection panel includes **Open camera reboot settings**. Confirming turns shared Live control OFF and opens the configured camera’s web page in a new tab. Sign in with the camera administrator account, then choose Setting → System → Initialize → Reboot. The button itself does not send a reboot command. If Safari blocks the tab, a clickable link appears. Re-enable Live manually after the camera returns. No camera credentials are stored in PTZ Local.

A direct reboot CGI endpoint has not been verified for SRG-300SE. Its published supported CGI command list does not list reboot/main.cgi: https://www.sony.com/electronics/support/res/manuals/E769/fe6985e9615ce7655336c1f6d128f8d5/E7691001M.pdf . Verify the actual firmware admin-page reboot request before implementing direct reboot; do not assume the endpoint from newer Sony models.

## Preset transition speed

Website preset buttons now use the direct HTTP CGI command confirmed by the user on the physical camera: `PresetCall=<camera-slot>,2`, without credentials. Default transition speed is **2**. The single slider (1–24) changes the speed sent with the next recall; there is no separate settings/apply request. Joystick/zoom and preset saving remain VISCA. CGI slots are VISCA memory indices plus one. No fast VISCA fallback is used for preset recall. The website detects the updated backend before allowing recalls, so restart PTZ Local after updating, then refresh Safari. Slider changes remain selected during polling; a new page initially uses the server's current speed.

Physical verification: the user confirmed the direct speed-2 test moved more slowly and did not require a camera login. The integrated website path uses the same HTTP helper; physical website verification is pending. Six controller tests and five slider checks pass. Live starts OFF after restarting.
