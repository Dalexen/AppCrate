#!/bin/bash
# build-app.sh: builds AppCrate for Apple silicon and Intel, then zips each app for release.
# Usage: scripts/build-app.sh [version]

# Stop at the first error, unset variable or failed pipe.
set -euo pipefail
# Work from the project's main folder.
cd "$(dirname "$0")/.."
# Use the given version, or 1.0.0.
VERSION="${1:-1.0.0}"
# Put finished files here.
DIST="dist"
# Start with an empty output folder.
rm -rf "$DIST"
# Create the folder for compiled icons.
mkdir -p "$DIST/icon"

# Compile the program for Apple silicon in the background, in its own build folder.
swift build -c release --product AppCrate --triple arm64-apple-macosx13.0 --scratch-path .build/arm64 &
# Remember that job so its result can be checked.
ARM_JOB=$!
# Compile the program for Intel at the same time.
swift build -c release --product AppCrate --triple x86_64-apple-macosx13.0 --scratch-path .build/x86_64 &
# Remember that job too.
INTEL_JOB=$!

# Keep the icon settings together: support macOS 13 and save the unneeded extra settings out of the way.
ICON_OPTIONS=(--app-icon AppIcon --platform macosx --minimum-deployment-target 13.0 --output-partial-info-plist "$DIST/icon/partial.plist")
# Compile the layered icon, plus a flat copy for older systems.
xcrun actool Resources/AppIcon.icon --compile "$DIST/icon" "${ICON_OPTIONS[@]}" >/dev/null

# Stop if the Apple silicon build failed.
wait "$ARM_JOB"
# Stop if the Intel build failed.
wait "$INTEL_JOB"

# Assemble one app: $1 is the label and the rest are the programs to include.
assemble() {
  # Read the label.
  local label="$1"
  # Leave only the program paths.
  shift
  # Choose where the app goes.
  local app="$DIST/$label/AppCrate.app"
  # Create the bundle's folders.
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  # Combine the programs, or copy the only one.
  lipo -create "$@" -output "$app/Contents/MacOS/AppCrate"
  # Remove debugging details, which include folder names from the build Mac.
  strip -S -x "$app/Contents/MacOS/AppCrate"
  # Add the app's description.
  cp Resources/Info.plist "$app/Contents/Info.plist"
  # Set the version.
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
  # Add both forms of the icon.
  cp "$DIST/icon/Assets.car" "$DIST/icon/AppIcon.icns" "$app/Contents/Resources/"
  # Sign with SIGN_IDENTITY if it is set, or without a certificate.
  codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
  # Check the signature.
  codesign --verify --strict "$app"
  # Zip the app without losing its metadata.
  ditto -c -k --keepParent "$app" "$DIST/AppCrate-$label.zip"
}

# Find the Apple silicon program.
ARM="$(swift build -c release --triple arm64-apple-macosx13.0 --scratch-path .build/arm64 --show-bin-path)/AppCrate"
# Find the Intel program.
INTEL="$(swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path .build/x86_64 --show-bin-path)/AppCrate"
# Make the Apple silicon app.
assemble apple-silicon "$ARM"
# Make the Intel app.
assemble intel "$INTEL"
# Make one app that runs natively on both.
assemble universal "$ARM" "$INTEL"
# Record checksums so downloads can be verified.
(cd "$DIST" && shasum -a 256 ./*.zip > SHA256SUMS.txt)
# List the results.
ls -lh "$DIST"
