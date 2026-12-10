#!/bin/bash
# Builds Voiceover.app and packs it for a release, as dist/Voiceover-<version>.zip with a
# SHA-256 checksum file.
#
# Usage: scripts/package-release.sh <version>
# The version must be the CFBundleShortVersionString in App/Info.plist, for example 0.1.0.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="${1:?give the version, for example 0.1.0}"
plist_version="$(plutil -extract CFBundleShortVersionString raw "${root}/App/Info.plist")"
if [ "${version}" != "${plist_version}" ]; then
	echo "ERROR: the version ${version} is not the version in App/Info.plist (${plist_version})." >&2
	echo "Change CFBundleShortVersionString in App/Info.plist, or use ${plist_version}." >&2
	exit 1
fi

"${root}/scripts/build-app.sh"
app="${root}/build/Voiceover.app"
codesign --verify --strict --verbose=1 "${app}"
archs="$(lipo -archs "${app}/Contents/MacOS/Voiceover")"
if [ "${archs}" != "arm64" ]; then
	echo "ERROR: the app is for ${archs}. Build the release on a Mac with Apple silicon." >&2
	exit 1
fi

dist="${root}/dist"
zip="Voiceover-${version}.zip"
mkdir -p "${dist}"
ditto -c -k --sequesterRsrc --keepParent "${app}" "${dist}/${zip}"
(cd "${dist}" && shasum -a 256 "${zip}" >"${zip}.sha256")
echo "Packed ${dist}/${zip}"
cat "${dist}/${zip}.sha256"
