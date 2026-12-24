#!/bin/bash
# Builds the Quest apk in a temporary copy of the project, so nobody playing from this folder
# notices. Slow and quiet on purpose: it leaves the Mac's memory and processor to others.
#   quest/build_quest.sh 0.2.0      makes quest/build/Leemuns-0.2.0.apk
set -euo pipefail
version="${1:?say which version, such as 0.2.0}"
IFS=. read -r major minor patch <<< "$version"
number=$((major * 10000 + minor * 100 + patch))   # has to go up with every release
room="$(cd "$(dirname "$0")/.." && pwd)"
godot=/Applications/Godot.app/Contents/MacOS/Godot
library="$HOME/Library/Application Support/Godot"
work="$(mktemp -d "${TMPDIR:-/tmp}/leemuns_quest.XXXXXX")"
trap 'rm -rf "$work"' EXIT

rsync -a --exclude /tests --exclude /tools --exclude /quest --exclude /NOTES.md --exclude /my_movement.cfg --exclude "*.command" "$room/" "$work/"
cp -R "$room/quest/addons" "$work/addons"
sed "s/@VERSION@/$version/; s/@NUMBER@/$number/" "$room/quest/export_presets.cfg" > "$work/export_presets.cfg"

# Godot's Android build template, with less memory for Gradle than it asks for.
mkdir -p "$work/android/build"
unzip -q "$library/export_templates/4.8.stable/android_source.zip" -d "$work/android/build"
printf '4.8.stable' > "$work/android/.build_version"
touch "$work/android/build/.gdignore"
sed -i '' 's/-Xmx[0-9]*m/-Xmx1800m/' "$work/android/build/gradle.properties"
printf '\norg.gradle.workers.max=2\norg.gradle.daemon=false\n' >> "$work/android/build/gradle.properties"

# Godot's own test key, the same as for earlier builds, so a new version installs over an old one.
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$library/keystores/debug.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
cd "$work"
nice -n 15 "$godot" --headless --audio-driver Dummy --path . --import
nice -n 15 "$godot" --headless --audio-driver Dummy --path . --export-release Quest "$work/Leemuns.apk"
mkdir -p "$room/quest/build"
mv "$work/Leemuns.apk" "$room/quest/build/Leemuns-$version.apk"
ls -l "$room/quest/build/Leemuns-$version.apk"
