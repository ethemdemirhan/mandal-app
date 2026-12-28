# Mandal

<img src="docs/images/icon.png" width="128" alt="App icon: a wooden clothes peg with eyes that holds a sheet of paper">

**My Archive, Neatly Displayed And Locked** · **English** · [Türkçe](README.tr.md)

A clipboard manager for macOS that never connects to a network. It keeps the texts, links and pictures you copy, encrypted on your Mac, and hangs them on shelves at the top of the screen.

> First version, tried on one Mac so far. No independent security audit has been made.

## What it does

- **Shelves:** press ⌃⌥V, type to search, press Enter to copy. Then paste with ⌘V where you need it.
- **Library:** folders, tags, names, notes, filters, trash and export.
- **Search:** forgives typing mistakes, finds text inside pictures, and can search for exact text or regular expressions.
- **Pictures:** draw, cover and crop. The original stays.
- **Screenshots:** saves new ones from a folder you choose.
- English and Turkish.

## What it does not save

Everything is off until you switch it on. Before anything is saved, the app looks for card numbers, IBANs, Turkish ID numbers, login tokens, private keys, API keys, links with secrets and your own rules. A match is not saved. Copies from password managers and copies marked as secret are skipped too.

No check is perfect. A number in a blurred picture can be missed.

## Protection and its limits

- Content is encrypted with AES-GCM. The key is wrapped by the Secure Enclave of your Mac, where there is one.
- The app runs in the macOS sandbox without the right to use a network. Pictures and formatted text are read in a separate process with even fewer rights.
- An optional lock asks for Touch ID or your password before it shows anything.
- Another program that runs under your user account can still read the clipboard itself. This app cannot prevent that.

More: [user guide](docs/user-guide.md) · [privacy](docs/privacy.md) · [threat model](docs/threat-model.md) · [security review](docs/security-review.md)

## Requirements

macOS 14 or newer. Tested only on macOS 27 with Apple silicon.

## Install

Download the disk image from the [Releases page](https://github.com/ethemdemirhan/mandal-app/releases) and follow the [user guide](docs/user-guide.md#install). The app is not notarized by Apple, so macOS stops it the first time.

## Building from source

```sh
git clone https://github.com/ethemdemirhan/mandal-app.git
cd mandal-app
scripts/build.sh Release
open .build/Release/Mandal.app
```

Built with Xcode 27.3. Xcode 26 should work too but was not tried. There are no dependencies.

For development:

```sh
scripts/test.sh            # all checks
scripts/package.sh         # disk image and checksum in dist/
```

## Update

New versions appear on the [Releases page](https://github.com/ethemdemirhan/mandal-app/releases). To hear about them, choose **Watch > Custom > Releases** on GitHub. The app never connects to a network, so it does not look for updates itself.

Quit the app from its menu bar icon first. Saved cards, folders, tags and settings stay. The steps that ⌘Z could take back and picture markup that you have not saved are lost. macOS may ask for your login password afterwards: [why](docs/user-guide.md#update).

**Disk image:** quit the app, open the new image, drag the app to Applications and choose **Replace**. If macOS stops it, allow it as in the [first installation](docs/user-guide.md#install).

**From source:** run this in the project folder. It quits the app, gets the newest version, builds it and opens it. macOS may ask once whether Terminal may control the app.

```sh
osascript -e 'quit app "Mandal"' &&
  git pull --ff-only &&
  scripts/build.sh Release &&
  open .build/Release/Mandal.app
```

If you copied the app to Applications, replace that copy with the new one from `.build/Release`.

[Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Changes](CHANGELOG.md) · [MIT License](LICENSE)
