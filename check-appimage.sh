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
# Also works out the oldest glibc the AppImage runs on, and writes it to the
# given file so the release can state it.
#
# Usage: check-appimage.sh <path to AppImage> [file to write the glibc version to]

set -e

appimage=$1
glibc_file=$2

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

echo "Checking for Windows binaries..."
while read -r file; do
	[ "$(head --bytes 2 "$file")" = "MZ" ] || continue
	echo "  FAIL $(realpath --relative-to "$root/squashfs-root" "$file") is a Windows binary"
	status=1
done < <(find "$root/squashfs-root" -name '*.node')

# Left out of the minimum glibc. Notion loads these only when one feature is
# used, so on an older glibc only that feature breaks:
#   progress_bar.node: the progress window of "Reset app data"
#   audio_proxy:       recording audio for meeting notes
optional='
@notionhq/desktop-native-ui/progress_bar.node
usr/lib/notion/audio_proxy
'

# The AppImage runs on the oldest glibc that every binary Notion needs accepts,
# so the minimum is the highest version any of them requires
echo "Working out the minimum glibc..."
min_glibc=
min_glibc_file=
while read -r file; do
	head --bytes 4 "$file" | grep --quiet ELF || continue
	required=$(objdump --dynamic-syms "$file" 2>/dev/null | grep --only-matching 'GLIBC_[0-9.]*' | sort --version-sort | tail --lines 1)
	[ -n "$required" ] || continue
	version=${required#GLIBC_}
	name=$(realpath --relative-to "$root/squashfs-root" "$file")
	optional_file=
	for pattern in $optional; do
		case "$name" in *"$pattern") optional_file=yes; break;; esac
	done
	if [ -n "$optional_file" ]; then
		echo "  skip $name needs glibc $version (optional feature)"
		continue
	fi
	if [ -z "$min_glibc" ] || [ "$(printf '%s\n%s' "$version" "$min_glibc" | sort --version-sort | tail --lines 1)" != "$min_glibc" ]; then
		min_glibc=$version
		min_glibc_file=$name
	fi
done < <(find "$root/squashfs-root" -type f)

if [ -z "$min_glibc" ]; then
	echo "  FAIL found no binaries linked against glibc"
	status=1
else
	echo "  needs glibc $min_glibc (set by $min_glibc_file)"
	[ -z "$glibc_file" ] || echo "$min_glibc" > "$glibc_file"
fi

[ $status -eq 0 ] && echo "AppImage looks good"
exit $status
