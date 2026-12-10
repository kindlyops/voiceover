#!/bin/bash
# Builds Voiceover.app and packs it for a release, as dist/Voiceover-<version>.zip with a
# SHA-256 checksum file.
#
# Usage: scripts/package-release.sh <version>
# The version must be the CFBundleShortVersionString in App/Info.plist, for example 0.1.0.
#
# To notarize the app, set these variables:
#   SIGN_IDENTITY    a "Developer ID Application" identity (see `security find-identity -v`)
#   NOTARY_PROFILE   a profile from `xcrun notarytool store-credentials`
#   NOTARY_KEYCHAIN  the keychain file that holds the profile (optional)
# Without NOTARY_PROFILE, the script packs the app without notarization.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="${1:?give the version, for example 0.1.0}"
plist_version="$(plutil -extract CFBundleShortVersionString raw "${root}/App/Info.plist")"
if [ "${version}" != "${plist_version}" ]; then
	echo "ERROR: the version ${version} is not the version in App/Info.plist (${plist_version})." >&2
	echo "Change CFBundleShortVersionString in App/Info.plist, or use ${plist_version}." >&2
	exit 1
fi

# Sends the app to the Apple notary service, waits for the result, and staples the ticket to the
# app, so that Gatekeeper can check the app without a network connection.
notarize() {
	local app="$1"
	if ! codesign -d --verbose=2 "${app}" 2>&1 | grep -q '^Authority=Developer ID Application:'; then
		echo "ERROR: NOTARY_PROFILE is set, but the app has no Developer ID Application signature." >&2
		echo "Set SIGN_IDENTITY to a Developer ID Application identity." >&2
		exit 1
	fi
	local profile=(--keychain-profile "${NOTARY_PROFILE}")
	if [ -n "${NOTARY_KEYCHAIN:-}" ]; then
		profile+=(--keychain "${NOTARY_KEYCHAIN}")
	fi

	local upload="${root}/build/Voiceover-notarize.zip"
	ditto -c -k --keepParent "${app}" "${upload}"
	echo "Sending the app to the notary service. This can take several minutes."
	local reply rc=0
	reply="$(xcrun notarytool submit "${upload}" "${profile[@]}" --wait --output-format json)" || rc=$?
	local status id
	status="$(plutil -extract status raw -o - - <<<"${reply}" 2>/dev/null || true)"
	id="$(plutil -extract id raw -o - - <<<"${reply}" 2>/dev/null || true)"
	if [ "${rc}" -ne 0 ] || [ "${status}" != "Accepted" ]; then
		echo "ERROR: notarization ended as '${status:-unknown}' (notarytool exit ${rc}):" >&2
		echo "${reply}" >&2
		if [ -n "${id}" ]; then
			xcrun notarytool log "${id}" "${profile[@]}" >&2
		fi
		exit 1
	fi
	echo "The notary service accepted submission ${id}."

	xcrun stapler staple "${app}"
	xcrun stapler validate "${app}"
	spctl --assess --type execute --verbose=2 "${app}"
}

"${root}/scripts/build-app.sh"
app="${root}/build/Voiceover.app"
codesign --verify --strict --verbose=1 "${app}"
archs="$(lipo -archs "${app}/Contents/MacOS/Voiceover")"
if [ "${archs}" != "arm64" ]; then
	echo "ERROR: the app is for ${archs}. Build the release on a Mac with Apple silicon." >&2
	exit 1
fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
	notarize "${app}"
fi

dist="${root}/dist"
zip="Voiceover-${version}.zip"
mkdir -p "${dist}"
ditto -c -k --sequesterRsrc --keepParent "${app}" "${dist}/${zip}"
(cd "${dist}" && shasum -a 256 "${zip}" >"${zip}.sha256")
echo "Packed ${dist}/${zip}"
cat "${dist}/${zip}.sha256"
