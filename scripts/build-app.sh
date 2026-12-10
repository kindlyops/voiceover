#!/bin/bash
# Builds build/Voiceover.app from the Swift package.
#
# SIGN_IDENTITY names a code signing identity (see `security find-identity -v -p codesigning`).
# Without it, the app gets an ad-hoc signature. macOS then asks for microphone access again after
# each build, because the signature changes.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="${root}/build/Voiceover.app"
identity="${SIGN_IDENTITY:--}"

swift build --package-path "${root}" -c release -Xswiftc -warnings-as-errors
bin="$(swift build --package-path "${root}" -c release --show-bin-path)"

# Swift Build links with the toolchain swiftc and without SDKROOT. The linker then records the
# minimum macOS version as the SDK version, and macOS shows the app in the macOS 14 design, without
# Liquid Glass. vtool records the SDK that the build used.
minimum="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "${root}/App/Info.plist")"
sdk="$(xcrun --sdk macosx --show-sdk-version)"

mkdir -p "${app}/Contents/MacOS"
# Write the binary to a new file, then rename it. An open copy of the app keeps its old file. If
# the build wrote into that file, macOS would kill the open app for an invalid code signature.
vtool -set-build-version macos "${minimum}" "${sdk}" -replace \
	-output "${app}/Contents/MacOS/Voiceover.new" "${bin}/Voiceover"
mv -f "${app}/Contents/MacOS/Voiceover.new" "${app}/Contents/MacOS/Voiceover"
cp "${root}/App/Info.plist" "${app}/Contents/Info.plist"
codesign --force --sign "${identity}" --options runtime \
	--entitlements "${root}/App/Voiceover.entitlements" "${app}"
echo "Built ${app}"
