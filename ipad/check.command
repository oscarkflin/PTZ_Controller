#!/bin/zsh
set -eu
cd "${0:A:h}"
export DEVELOPER_DIR="/Users/hope/Applications/Xcode.app/Contents/Developer"
mkdir -p build/checks
xcrun swiftc -module-cache-path build/checks/cache PTZDirect/VISCA.swift PTZDirect/Transport.swift tests/main.swift -o build/checks/PTZChecks
build/checks/PTZChecks
