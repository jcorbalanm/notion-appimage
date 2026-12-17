# Without this a failed step is silently skipped and the build "succeeds"
# with a broken or missing AppImage.
set -e

mkdir build
pushd build

curl --location https://www.notion.so/desktop/windows/download --output installer

7z e installer \$PLUGINSDIR/app-64.7z
7z x app-64.7z resources/
npx --yes @electron/asar extract resources/app.asar app

sqlite=$(node --print "require('./app/package.json').dependencies['better-sqlite3']")

# Download better-sqlite3
# It's a git:// URL, don't bother doing it otherwise
npm pack better-sqlite3@$sqlite
tar --extract --file better-sqlite3-*.tgz

# The Windows package ships a Windows better_sqlite3.node, which makes Notion's
# sqlite server exit at startup with "invalid ELF header". better-sqlite3 is
# built on Node-API, which is ABI stable across Node and Electron, so the
# published Linux binary can be dropped in as-is - no rebuild, no toolchain.
cp package/prebuilds/linux-x64.node app/node_modules/better-sqlite3/build/Release/better_sqlite3.node

pushd app

# Official icon is not recognized by electron builder.
# --force because Notion stopped shipping icon.ico as of 7.46.0.
rm --force icon.ico
cp ../../assets/icon.png .

# Notion resolves its tray icon against process.resourcesPath, but the Windows
# package ships no icon that loads on Linux. new Tray() throws on a missing
# file, so without these there is no tray icon and no way to quit but pkill.
mkdir ../tray
cp ../../assets/notion-dark-jsdelivr-net.png ../tray/linuxTrayIcon.png
cp ../../assets/notion-light-jsdelivr-net.png ../tray/linuxTrayIconInverted.png

# - Keep the Linux tray icon branch reachable (the next rule would otherwise
#   force the Windows .ico branch, which no longer resolves to a real file)
# - Patch platform detection
# - Disable auto update
patch() {
	if ! grep --quiet -- "$1" .webpack/main/index.js; then
		echo "build.sh: pattern no longer matches Notion's code: $1" >&2
		exit 1
	fi
	sed --in-place "s/$1/$2/g" .webpack/main/index.js
}

patch 'if("win32"===process.platform)\([A-Za-z_$][A-Za-z0-9_$]*\)="trayIcon\.ico"' 'if(false)\1="trayIcon.ico"'
patch '"win32"===process.platform' '(true)'
patch '[A-Za-z_$][A-Za-z0-9_$.]*\.getState()\.app\.preferences?\.isAutoUpdaterDisabled' '(true)'

# Don't let electron-builder rebuild native dependencies
# https://www.electron.build/cli
npx --yes electron-builder@25 --linux appimage --config.npmRebuild=false \
	--config.extraResources.from=../tray --config.extraResources.to=. \
	--config.electronVersion="$(7z e -so ../app-64.7z version)"
popd

popd
