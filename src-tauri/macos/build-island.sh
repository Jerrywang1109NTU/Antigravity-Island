#!/bin/bash
# Build just the Antigravity window adapter using the macOS system frameworks.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"
arch="$2"
mkdir -p "$out"
output=(-emit-library -static -o "$out/libAntigravityIsland.a")
if [ "${3:-}" = test ]; then
    output=(-o "$out/IslandTests" macos/tests/IslandTests.swift)
elif [ "${PROFILE:-}" = debug ]; then
    output+=(-D ISLAND_DEBUG)
else
    output+=(-O)
fi
xcrun --sdk macosx swiftc -swift-version 5 -target "$arch-apple-macosx14.0" \
    -parse-as-library -whole-module-optimization -module-name AntigravityIsland \
    "${output[@]}" macos/Island/*.swift
