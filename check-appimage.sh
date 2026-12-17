#!/usr/bin/env bash
# Verify a built AppImage before it is published.
#
# Both checks exist because both failures have already shipped to users:
#
#   - Releases 7.23.0 to 7.46.0 shipped the Windows better_sqlite3.node, so
#     Notion's sqlite server exited at startup with "invalid ELF header".
#   - Releases before that compiled better-sqlite3 on the CI runner, so the
#     binary required the runner's glibc and would not start on older distros.
#
# Usage: check-appimage.sh <path to AppImage> [max glibc version]

set -e

appimage=$1
max_glibc=${2:-2.35}

if [ ! -f "$appimage" ]; then
	echo "check-appimage: no such file: $appimage" >&2
	exit 1
fi

# The squashfs payload starts right after the ELF section headers
offset=$(node --print "
	const fs = require('fs');
	const fd = fs.openSync('$appimage', 'r');
	const header = Buffer.alloc(64);
	fs.readSync(fd, header, 0, 64, 0);
	Number(header.readBigUInt64LE(0x28)) + header.readUInt16LE(0x3a) * header.readUInt16LE(0x3c);
")

root=$(mktemp --directory)
trap 'rm --recursive --force "$root"' EXIT
unsquashfs -offset "$offset" -dest "$root/squashfs-root" -quiet -no-progress "$appimage" > /dev/null

status=0

# Notion bundles a few modules that only ever have a Windows build. They have
# no Linux counterpart, ship in every AppImage, and are not loaded on Linux,
# so they are expected. Anything else arriving as a Windows binary means a
# native module was not replaced with its Linux build and is a real failure.
expected_windows='
@vscode/windows-registry
@notionhq/desktop-native-ui/progress_bar.node
@notionhq/desktop-native/build/Release/win_utils.node
'

echo "Checking for Windows binaries..."
while read -r file; do
	[ "$(head --bytes 2 "$file")" = "MZ" ] || continue
	name=$(realpath --relative-to "$root/squashfs-root" "$file")
	expected=
	for pattern in $expected_windows; do
		case "$name" in *"$pattern"*) expected=yes; break;; esac
	done
	if [ -n "$expected" ]; then
		echo "  skip $name (no Linux build exists)"
		continue
	fi
	echo "  FAIL $name is a Windows binary"
	status=1
done < <(find "$root/squashfs-root" -name '*.node')

# A binary built against a newer glibc than the oldest supported distro has
# will not start there, and the failure looks identical to a missing library
echo "Checking glibc requirements (max $max_glibc)..."
while read -r file; do
	head --bytes 4 "$file" | grep --quiet ELF || continue
	required=$(objdump --dynamic-syms "$file" 2>/dev/null | grep --only-matching 'GLIBC_[0-9.]*' | sort --version-sort | tail --lines 1)
	[ -n "$required" ] || continue
	version=${required#GLIBC_}
	if [ "$(printf '%s\n%s' "$version" "$max_glibc" | sort --version-sort | tail --lines 1)" != "$max_glibc" ]; then
		echo "  FAIL $(realpath --relative-to "$root/squashfs-root" "$file") needs glibc $version"
		status=1
	fi
done < <(find "$root/squashfs-root" -type f)

[ $status -eq 0 ] && echo "AppImage looks good"
exit $status
