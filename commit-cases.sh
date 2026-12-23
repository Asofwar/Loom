#!/bin/bash
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
xcrun swiftc -O commit-cases.swift -o /tmp/commit-cases && caffeinate -i /tmp/commit-cases; rm -f /tmp/commit-cases
