#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
xcrun swiftc -swift-version 6 -module-cache-path build/cache Sources/Audio.swift Sources/Router.swift Tests/Check.swift -o build/check
build/check
xcrun swiftc -swift-version 6 -D PANEL_TEST -module-cache-path build/cache Sources/Audio.swift Sources/Router.swift Sources/Panel.swift Tests/Check.swift Tests/PanelCheck.swift -o build/panel-check
build/panel-check
