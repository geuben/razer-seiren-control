#!/bin/zsh
# Builds a universal SeirenMute.app and packages it with the install scripts
# into dist/SeirenMute.zip. The app is left ad-hoc signed; install.sh re-signs
# it on the target Mac with a stable local identity.
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release --arch arm64 --arch x86_64
bin=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/seiren-mute

stage=dist/SeirenMute
rm -rf dist
mkdir -p "$stage/SeirenMute.app/Contents/MacOS"
cp packaging/Info.plist "$stage/SeirenMute.app/Contents/"
cp "$bin" "$stage/SeirenMute.app/Contents/MacOS/seiren-mute"
codesign --force -s - -i local.seiren-mute "$stage/SeirenMute.app"
cp scripts/install.sh scripts/uninstall.sh scripts/seirenctl "$stage/"

(cd dist && ditto -c -k --norsrc --noextattr --keepParent SeirenMute SeirenMute.zip)
echo "built dist/SeirenMute.zip ($(lipo -archs "$stage/SeirenMute.app/Contents/MacOS/seiren-mute"))"
