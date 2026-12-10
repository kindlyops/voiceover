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

mkdir -p "${app}/Contents/MacOS"
# Copy the binary to a new file, then rename it. An open copy of the app keeps its old file. If
# the build wrote into that file, macOS would kill the open app for an invalid code signature.
cp "${bin}/Voiceover" "${app}/Contents/MacOS/Voiceover.new"
mv -f "${app}/Contents/MacOS/Voiceover.new" "${app}/Contents/MacOS/Voiceover"
cp "${root}/App/Info.plist" "${app}/Contents/Info.plist"
codesign --force --sign "${identity}" --options runtime \
	--entitlements "${root}/App/Voiceover.entitlements" "${app}"
echo "Built ${app}"
