<div align="center">

<img src="docs/images/icon.png" width="128" alt="App icon: a wooden clothes peg with eyes that holds a sheet of paper">

# Mandal

**My Archive, Neatly Displayed And Locked**

A clipboard manager for macOS that encrypts what you copy and never goes online.
Copy something, and it hangs on the line until you need it.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**English** · [Türkçe](README.tr.md)

<img src="docs/images/shelves-en.png" width="820" alt="The shelves: pictures, texts and links hang on three clothes lines, held by wooden pegs">

</div>

## Security first

Passwords, card numbers and private messages all pass through the clipboard. Mandal is built around this:

| | |
|---|---|
| 🔐 **Encrypted on your Mac** | Texts, pictures, thumbnails and names are encrypted with AES-GCM. The key is wrapped by the Secure Enclave of your Mac, where there is one. |
| 📡 **No network, enforced by macOS** | Mandal has no network permission, so it cannot send your copies anywhere. No account, no telemetry, no update check. |
| 🙈 **Secrets are not saved** | Card numbers, IBANs, Turkish ID numbers, login tokens, private keys, API keys, links with secrets and your own rules are checked before anything is saved. Copies from password managers and copies marked as secret are skipped. |
| 🧱 **Pictures are opened in a separate process** | It has even fewer rights than the app: no network and no access to your files. If a harmful picture takes it over, it is locked in there. |
| ✋ **Off until you switch it on** | You choose whether texts, links and pictures are saved. An optional lock asks for Touch ID or your password before it shows anything. |
| 🕶️ **A log without your data** | Copied content, searches, file names and paths are never logged. The log stays on your Mac. |

You do not have to take our word for it. This lists every permission of the installed app, and there is no network among them:

```sh
codesign -d --entitlements - /Applications/Mandal.app
codesign -d --entitlements - /Applications/Mandal.app/Contents/XPCServices/ParserService.xpc
```

**What it cannot do:** no check is perfect, for example a number in a blurred picture can be missed. Another program that runs under your user account can still read the clipboard itself.

The [threat model](docs/threat-model.md) lists 41 threats, what is done about each, and the risks that remain. No independent audit has been made. If you find a problem, please [report it privately](SECURITY.md).

## What it does

| | |
|---|---|
| **Shelves** | Pictures, texts and links on three lines. Search, preview, pin, move, or drag several cards at once into another app. |
| **Library** | Folders, tags, names, notes, filters, trash and export. |
| **Search** | Forgives typing mistakes, finds text inside pictures, and can search for exact text or regular expressions. |
| **Pictures** | Draw, cover and crop. The original stays. |
| **Screenshots** | Saves new ones from a folder you choose. |
| **Languages** | English and Turkish. |

## Shortcuts

| Key | Does |
|---|---|
| ⌃⌥V | Open or close the shelves. Can be changed in Settings |
| Type | Search |
| Arrow keys, Enter | Choose a card and copy it. Then paste with ⌘V |
| Space | Preview |
| ⌘K or right click | Everything else: pin, folder, tags, mark up, delete |

The [user guide](docs/user-guide.md) describes the rest.

## Installation

1. Download the `.dmg` file from the [latest release](https://github.com/ethemdemirhan/mandal-app/releases/latest). It is built for macOS 14 or later, on Apple silicon and Intel.
2. Open it and drag Mandal to **Applications**.
3. Open Mandal. macOS will say that it could not verify the app, see below.
4. If you trust the source, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Mandal.

Mandal has no Dock icon. It lives in the menu bar, and its first window asks what may be saved.

**Why the warning?** Apple checks only apps of developers with a paid membership, and this project has none. The app is therefore not notarized. If you do not want to trust a download, build the app from its source. To compare your download with the published checksum:

```sh
shasum -a 256 ~/Downloads/Mandal-*.dmg
```

### Building from source

You need Xcode. Version 27.3 was used; Xcode 26 should work too but was not tried. There are no dependencies.

```sh
git clone https://github.com/ethemdemirhan/mandal-app.git
cd mandal-app
scripts/build.sh Release
open .build/Release/Mandal.app
```

Mandal was tried by hand only on macOS 27 with Apple silicon. macOS 14, 15 and 26 and Intel Macs have not been tried by hand yet, so reports are welcome.

### Updating

Mandal never looks for updates itself. New versions are on the [releases page](https://github.com/ethemdemirhan/mandal-app/releases), and **Watch → Custom → Releases** on GitHub tells you about them.

Saved cards, folders, tags and settings stay. The steps that ⌘Z could take back and picture markup that you have not saved are lost.

- **Downloaded app:** quit Mandal from its menu bar icon, install the new `.dmg` as above and choose **Replace**.
- **Built from source:** run this in the `mandal-app` folder. It quits Mandal, gets the newest version, builds it and opens it:

```sh
osascript -e 'quit app "Mandal"' &&
  git pull --ff-only &&
  scripts/build.sh Release &&
  open .build/Release/Mandal.app
```

If you copied the app to Applications, replace that copy with the new one from `.build/Release`. macOS may ask once whether Terminal may control the app, and after an update it may ask for your login password: [why](docs/user-guide.md#update).

## Documentation

| Document | Content |
|---|---|
| [User guide](docs/user-guide.md) | Shelves, Library, settings, updating, removing |
| [Privacy](docs/privacy.md) | What is saved, where, and for how long |
| [Threat model](docs/threat-model.md) | What can go wrong, what is done about it, remaining risks |
| [Security review](docs/security-review.md) | What was checked and measured |
| [Architecture](docs/architecture.md) | Processes and modules |
| [Logging](docs/logging.md) | Events and error codes |
| [Release](docs/release.md) | Packaging and publishing |
| [Changelog](CHANGELOG.md) | What changed |

## Contributing

Bug reports and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems privately, as described in [SECURITY.md](SECURITY.md).

```sh
scripts/test.sh            # all checks
scripts/package.sh         # disk image and checksum in dist/
```

## License

[MIT](LICENSE). See also [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
