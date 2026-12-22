**Note:** This is just an up to date version of @kidonng Appimage. I just updated the GitHub Action and made it run every day for always up-to-date releases. I was unable to get this changes merged in the old repository, so i created this one as a standalone instead of a for so it appears on Google and GitHub searches.

# Notion AppImage

![Screenshot](https://i.redd.it/vlp26kemu3wb1.png)

**THIS IS AN UNOFFICIAL REPACK, USE AT YOUR OWN RISK**

Repacks [Notion's official Linux app](https://app.linux-packages.notion.com/) as an [AppImage](https://appimage.org/), for x86_64 and aarch64.

Notion ships its Linux app only as a Flatpak. This project takes the app straight out of that Flatpak, after checking Notion's signature, and packs it as is, without modifying any of Notion's files. If you can use Flatpak, [Notion's own package](https://app.linux-packages.notion.com/) is the better choice.

## Usage

Get the app via [GitHub releases](https://github.com/jcorbalanm/notion-appimage/releases/latest), then launch.

As an AppImage, it requires [FUSE](https://github.com/AppImage/AppImageKit/wiki/FUSE) to run.

Auto-update is disabled outside Flatpak. Download a new release to update.

Notion runs sandboxed where the distro allows unprivileged user namespaces. Where they are blocked (Ubuntu 24.04+ by default) it starts without the sandbox, since it could not start at all otherwise.

Needs the same glibc as Notion's own Linux build. Each release lists the version it needs (2.38 as of Notion 7.46.0, e.g. Ubuntu 24.04, Debian 13, Fedora 39). On distros older than glibc 2.43, **Reset app data** shows an error dialog because its progress window needs a newer glibc. To reset by hand, quit Notion and delete `~/.config/Notion`.

---

To create a shortcut in your application menu:

- Edit [`assets/Notion.desktop`](assets/Notion.desktop) to point to the AppImage and copy to `~/.local/share/applications`
- Copy [`assets/icon.png`](assets/icon.png) to `.local/share/icons/hicolor/256x256/apps`

## Build

Prepare dependencies:

- `ostree`
- `squashfs-tools`
- Node.js 22 & npm
- curl and standard Unix tools

Then run [`build.sh`](build.sh). It builds for the machine's own architecture and writes `build/Notion-<version>-<arch>.AppImage`. [`check-appimage.sh`](check-appimage.sh) verifies the result.

## Q&A

### Why this over alternatives (e.g. web version)?

[Please read my Reddit post.](https://www.reddit.com/r/Notion/comments/17f8jhg/notion_desktop_app_on_linux_unofficial/)

### Why AppImage?

I would rather use the web version than other solutions.

If you are on Arch Linux, I recommend [`notion-app-electron`](https://aur.archlinux.org/packages/notion-app-electron) on AUR which is (co-)maintained by me.

### What about [notion-enhancer](https://github.com/notion-enhancer/notion-repackaged)?

notion-enhancer's development is snailing and last release was almost two years ago, at the end of 2021. There are several showstoppers even if you use the vanilla repacked version without notion-enhancer.

This project is inspired by notion-enhancer, albeit sharing no code.
