# SimQuiet

[Инструкция на русском](README.ru.md)

SimQuiet is a macOS menu bar app that routes iOS simulator audio to [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole). Use it to keep your Mac speakers free of simulator audio while testing. No Xcode scheme changes are required.

**Version 0.1.1 · Source build**
Tested on Apple Silicon with macOS 27.2.1, Xcode 27.2 and an iOS 26.2 simulator. Install the full Xcode 27 toolchain and BlackHole 2ch separately. SimQuiet uses the Xcode selected by `xcode-select`.

## Build and run

```sh
git clone https://github.com/torburg/SimQuiet.git
cd SimQuiet
bash test.sh
bash build.sh
open build/SimQuiet.app
```

The build script creates a locally signed app for your Mac. No Apple Developer account is needed to build it. To keep the app, quit it and copy it to Applications before enabling **Open at login**.

## Route audio

1. Boot an iOS simulator. Click the SimQuiet icon in the menu bar. The counter shows how many running simulators use BlackHole.
2. Click **BlackHole** on the desired simulator’s row. The panel stays open and shows **BlackHole 2ch** after Xcode confirms the route. Check the output in Device Hub under **Device → Sound → Sound Output**.
3. Choose **System** for one simulator or **Restore outputs and pause** for all outputs managed by SimQuiet.

**Auto-route to BlackHole** is off by default. When enabled, it checks booted iOS simulators about every eight seconds, so the first sounds may still play. It only switches devices using System. SimQuiet leaves your Mac's output, microphone, and manually pinned audio devices alone. Use **Exclude from automation** for simulators managed by another script or used for audio testing.

## When does sound return?

SimQuiet tracks booted devices. Stopping a Run or Test session in Xcode may leave the simulator running and routed to BlackHole. Quitting SimQuiet normally restores the outputs it changed. If a simulator is shut down, reopen SimQuiet when the simulator is booted so the pending restore can finish.

If the app quits unexpectedly, reopen it and choose **Restore outputs and pause**. You can also select **System** in Device Hub. SimQuiet stores its settings and restore state in `~/Library/Application Support/SimQuiet/routes.json`.

The app does not record audio. BlackHole is a virtual audio device, so apps listening to its input can receive sound sent to it.
