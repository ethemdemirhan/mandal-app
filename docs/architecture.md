# Architecture

**English** · [Türkçe](tr/architecture.md)

```
App (menu bar, windows)
 ├─ Localization   interface texts, English and Turkish
 ├─ Capture        clipboard, exclusions, order of the checks
 ├─ FileSecurity   master key, encryption, search for sensitive data
 ├─ Storage        encrypted archive, folders, cleaning
 ├─ Search         words with typing mistakes, exact text, regular expressions
 ├─ Shelves        what shelves and Library show, filters, selection, export names; no interface code
 ├─ Markup         drawing on pictures and cropping
 ├─ ServiceBridge  XPC client ──► parser service (separate process, own sandbox)
 ├─ PeerTrust      code-signing requirement for both ends
 ├─ Observability  trace, log files, log reader
 └─ Core           error codes and shared types
```

Feature modules never import each other. `App` connects them.

## Rules

- `Core` depends on nothing. `Observability`, `Localization` and `FileSecurity` depend only on `Core`. `Capture` uses `FileSecurity` for the checks and gets the parser and the archive as protocols.
- The parser service links only `Core`, `Observability`, `Parsers`, `PeerTrust` and `ServiceBridge`. Only the service links `Parsers`. It has no code that reads the key.
- Errors cross module borders only as `CodedError`. System error texts are dropped, because they may contain paths.
- Every operation has one `traceId`. Each step is a child span with one `step.finished` event. See [logging.md](logging.md).

## Way of a copy

1. `CaptureController` looks at the change count of the clipboard about every 0.4 seconds.
2. `ClipboardReader` checks marks, secure input and ignored apps, then reads one representation.
3. Pictures, RTF and HTML go to the parser service. It returns plain pixels and text.
4. `SensitiveScanner` checks the text. A match, an error or a timeout means: not saved.
5. The archive receives exactly what was checked.

Screenshots from the chosen folder (`ScreenshotWatcher`) and pictures from the editor join at step 3. The editor saves a new record; the original stays.

## Key and encryption

1. The first use creates a random 256-bit master key.
2. A Secure Enclave key of this Mac wraps it. The keychain holds only the wrapped form.
3. Each purpose (content, details, thumbnail, settings) uses its own key derived with HKDF.
4. AES-GCM seals each value with a new nonce. Purpose, record ID and schema version are authenticated, so a value cannot be moved.

On a Mac without a Secure Enclave the keychain holds the master key itself. If encrypted data exists but the key is missing, the app reports it and never creates a new key.

## Archive

- `archive.db` (SQLite of macOS) has one row for each record: details, full text and thumbnail, each sealed on its own. `Pictures/` has one sealed file for each picture.
- Pictures are stored as compressed pixels (LZFSE), so the app needs no picture decoder to show them.
- Details are opened at the start and stay in memory. 10,000 records took about 80 ms in the unit test.
- Memory changes only after the disk did. A picture file without a record is removed at the next start.
- Damaged records are hidden and counted, never deleted.

## Shelves

- `ShelfController` owns the panel, the global shortcut, the wait at the top edge and all keys. The panel takes the keyboard without making the app active, so the user's app stays in front.
- `ShelfState` decides what is shown, focused and selected. `LibraryModel` changes the archive first and then reads it again. Undo puts back the earlier details of the changed records.
- Each shelf shows at most 200 cards. Older ones are found by typing.

## Library

- `LibraryState` applies section, filters and search and owns the selection. `RecordActions` asks for names, confirmations and the export folder; the shelves use the same actions.
- A folder shows what is in the folders inside it too. Deleting a folder moves its content one level up.

## Search

- `SearchEngine` keeps every different word once and compares the query with that list. I, ı, İ and i are one letter, and accents do not matter.
- Words: every word must appear; from 4 letters on one mistake is allowed, from 8 letters on two. Exact text: the words in this order. Regular expression: see T12 in the threat model.
- Only the first 20,000 characters of a text are searched.
- Measured once on an Apple silicon Mac with 10,000 records of 25 words: words 4 to 5 ms, exact text 1 ms, regular expression 49 ms, building the index 370 ms.

## Checks

`scripts/test.sh` runs everything: source rules, product name, unit tests, release bundle and a self-check with the real keychain, Secure Enclave and XPC service. In a Debug build, `--picture <welcome|general|capture|privacy|log|shelves> <en|tr>` writes a picture of a window and `--trial` starts the app with its own empty archive, key and clipboard. `--trial --samples` adds made-up copies. The self-check also presses every key of the shelves.
