#!/usr/bin/env bash
# Build the Notion AppImage from Notion's official Linux release.
#
# Notion publishes its Linux app as a Flatpak in an OSTree repository at
# https://app.linux-packages.notion.com/. The app inside is a plain native
# Electron build, so it is repacked exactly as Notion ships it: no Windows
# installer, no patching of Notion's files, no electron-builder.
#
# Builds for the machine's own architecture (x86_64 or aarch64), because the
# checks in check-appimage.sh need to read the binaries natively.
#
# Requires: ostree, squashfs-tools, curl, Node.js & npm, standard Unix tools.
# Output:   build/Notion-<version>-<arch>.AppImage

set -euo pipefail

arch=$(uname -m)
case $arch in
	x86_64 | aarch64) ;;
	*) echo "build.sh: unsupported architecture: $arch" >&2; exit 1 ;;
esac

remote=https://app.linux-packages.notion.com
app_id=com.notion.app.desktop.notion
ref=app/$app_id/$arch/stable
appimagetool=https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$arch.AppImage

mkdir build
cd build

# Pull the release and verify it against Notion's signing key, so a tampered
# mirror or a man in the middle fails the build instead of being repacked.
curl --fail --silent --show-error --location "$remote/notion.gpg" --output notion.gpg
ostree init --repo=repo --mode=bare-user
ostree remote add --repo=repo --gpg-import=notion.gpg notion "$remote"
ostree pull --repo=repo notion "$ref"
ostree checkout --repo=repo --user-mode "$ref" flatpak

# Everything outside lib/$app_id is Flatpak plumbing (zypak, the Electron
# BaseApp's libraries) that a regular desktop already provides
mkdir --parents AppDir/usr/lib
mv "flatpak/files/lib/$app_id" AppDir/usr/lib/notion

npx --yes @electron/asar extract-file AppDir/usr/lib/notion/resources/app.asar package.json
version=$(node --print "require('./package.json').version")

cat > AppDir/AppRun <<'EOF'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")

# chrome-sandbox can't be setuid inside an AppImage, so Chromium can only
# sandbox through unprivileged user namespaces. Where those are blocked
# (Ubuntu 24.04+ by default) Notion aborts at launch, so run it unsandboxed.
if [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ] ||
	! unshare --user --map-root-user true 2>/dev/null; then
	set -- --no-sandbox "$@"
fi

exec "$here/usr/lib/notion/Notion" "$@"
EOF
chmod +x AppDir/AppRun

# Notion's own desktop entry, pointed at the AppImage
sed --expression 's/^Exec=.*/Exec=AppRun %U/' \
	--expression 's/^Icon=.*/Icon=notion/' \
	--expression '/^$/d' \
	"flatpak/export/share/applications/$app_id.desktop" > AppDir/notion.desktop
grep --quiet '^StartupWMClass=' AppDir/notion.desktop || echo 'StartupWMClass=Notion' >> AppDir/notion.desktop

for icon in flatpak/export/share/icons/hicolor/*/apps/"$app_id".png; do
	size=$(basename "$(dirname "$(dirname "$icon")")")
	mkdir --parents "AppDir/usr/share/icons/hicolor/$size/apps"
	cp "$icon" "AppDir/usr/share/icons/hicolor/$size/apps/notion.png"
done
cp AppDir/usr/share/icons/hicolor/256x256/apps/notion.png AppDir/notion.png
ln --symbolic notion.png AppDir/.DirIcon

# Unpack appimagetool instead of running the AppImage, so building needs
# neither FUSE nor a host that lets an AppImage execute directly (containers,
# and hosts with an AppImage binfmt handler, often don't).
# The squashfs payload starts right after the ELF section headers.
curl --fail --silent --show-error --location "$appimagetool" --output appimagetool.AppImage
offset=$(node --print "
	const fs = require('fs');
	const header = Buffer.alloc(64);
	fs.readSync(fs.openSync('appimagetool.AppImage', 'r'), header, 0, 64, 0);
	Number(header.readBigUInt64LE(0x28)) + header.readUInt16LE(0x3a) * header.readUInt16LE(0x3c);
")
unsquashfs -offset "$offset" -dest appimagetool -quiet -no-progress appimagetool.AppImage > /dev/null
ARCH=$arch appimagetool/AppRun --no-appstream AppDir "Notion-$version-$arch.AppImage"
