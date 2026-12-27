# Threat model

Türkçe: [tr/threat-model.md](tr/threat-model.md)

Status: phase 5, 2026-12-27. Controls are **planned** unless section 9 lists them as built. Section 8 lists what a throwaway probe has measured. Update this file whenever an input, permission or process is added.

Method: STRIDE per trust boundary. NIST SSDF and OWASP ASVS are used as references; no certification or complete security is claimed.

## 1. Assets

| ID | Asset | Why it matters |
|---|---|---|
| A1 | Clipboard history: text, links, images | May contain personal or work secrets |
| A2 | Derived data: OCR text, thumbnails, annotations, search index | Reveals as much as the original |
| A3 | Organisation data: names, notes, tags, folders, source app, timestamps | Reveals habits and context |
| A4 | Master key | Opens A1 to A3 |
| A5 | Logs and diagnostics export | Leaves the machine when shared |
| A6 | Settings: exclusions, detectors, capture switches | Weakening them silently disables protection |
| A7 | Signed app bundle | Changing it defeats every control |

## 2. Data flow and trust boundaries

```
other apps --> [B1 pasteboard] --> Capture --> [B2 XPC] --> parser service
screenshot folder --> [B3 files] -----^            (decode, text, OCR)
                                      |
                        exclusion and sensitive-data checks (main app)
                                      |
                                   Storage --> [B4 disk], [B5 Keychain]
                                      |
        user <-- shelves, Library --> [B6 outbound: copy, drag, export, paste]
                         logs ------> [B7 log file, diagnostics export]
```

Everything entering through B1, B2 and B3 is hostile until validated. Replies from the parser service are also untrusted: they are bounded and validated again.

## 3. Adversaries

| Adversary | In scope |
|---|---|
| A web page or document that prepares hostile clipboard content | Yes |
| Someone who obtains the disk, a backup or a copied container | Yes, while the Keychain stays protected |
| Someone at the unlocked Mac | Partly, with the optional Touch ID lock |
| Someone who receives a diagnostics export | Yes |
| A supply chain attacker | Yes: no third-party dependencies by default, signed releases |
| Malware running as the same user | **Limited**, see section 6 |
| Root, a compromised kernel, physical memory attacks | No |

## 4. Why parsing runs in an XPC service

Image, RTF and HTML parsers are complex and handle attacker-controlled bytes. A bug in one of them should not expose the key or the archive.

- The main app holds the master key, the decrypted index and user-selected folder access. The parser service holds none of these.
- The service has its own sandbox with no network and no file-access entitlements. It receives bytes and returns bounded results: a re-encoded bitmap, plain text, OCR text.
- A crash or hang ends the service, not the app. The app applies a deadline, records a failed outcome and does **not** save the item.
- The app requires the service's code signature, and the service requires the app's.
- HTML is never rendered. The `NSAttributedString` HTML importer is not used, because it relies on WebKit and may load remote resources. HTML is reduced to text by a small extractor.
- OCR also runs in the service, because it decodes the same hostile image.

Cost: extra copies, start-up latency and more code. Limits: a compromised service can still see the item being parsed, and can lie, for example by returning no OCR text so that a secret in an image is missed. The main app still renders text through system text layout, which is itself an attack surface.

Rejected alternative: parsing in the main app. It is simpler, but one parser bug would reach the key.

## 5. Threats and planned controls

S spoofing, T tampering, R repudiation, I information disclosure, D denial of service, E elevation of privilege.

### B1 Pasteboard

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T01 | I | Password manager content is captured | Concealed, transient and auto-generated markers and the exclusion list are checked before content is read | Depends on the source app setting markers |
| T02 | S | Source app is misattributed | Compare the frontmost app with `org.nspasteboard.source`; exclude if **either** matches | Attribution is a guess: background apps can write, focus can change between polls, and the marker can be forged |
| T03 | T | Contents change between the check and the read | Record `changeCount` before and after reading; on a mismatch, discard and re-evaluate | Fast successive copies can be missed entirely |
| T04 | I | Typed secrets are captured during secure input | Pause while `IsSecureEventInputEnabled` is true and show it in the status icon | Another app may leave the flag on, so capture stays paused |
| T05 | I | Content from another device is stored | Skip `com.apple.is-remote-clipboard` by default | Relies on the system marker |
| T06 | D | Huge or slow (promised) content | Per-type limits, item-count limit, deadline, one item in flight | The API returns whole data, so memory may spike before the size is known |
| T07 | E | Malformed image, RTF or HTML exploits a parser | XPC service (section 4), type sniffing, pixel limit before full decode | A sandbox escape in a system framework |
| T08 | I | Capture runs without informed consent | All capture is off at first launch; one-click pause; system pasteboard permission is respected | None noted |

### Sensitive-data checks

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T10 | I | A secret passes the detectors | Validated detectors, all on by default, plus user rules; run before any write | Passwords without a pattern, unknown token formats, split or encoded values **are** missed |
| T11 | I | A secret inside an image is missed | OCR, then the same detectors; no image is saved if OCR fails or exceeds its deadline | OCR can misread silently. Stated in the UI |
| T12 | D | A hostile text or user rule causes catastrophic backtracking | Bounded scanners for built-in detectors; length limits, time budget and cancellation for regex | An expired budget means the item is not saved |
| T13 | I | The representation checked differs from the one stored | Store only what was checked. Unchecked representations are dropped | Loss of rich formatting |
| T14 | I | The "not saved" notice reveals the value | Show the type only, never the content | The type itself is visible on screen |

### B2 XPC

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T20 | S | Another process impersonates either end | Code-signing requirement on the connection; the service is embedded in the bundle | Without a paid team the requirement can only name the identifier, which another ad hoc signed program can copy |
| T21 | T | The service returns malformed data | Bounded types, dimension and length checks, secure coding | A compromised service can return false but valid text |
| T22 | D | The service hangs or crash-loops | Deadline, restart back-off, fail closed | Images are not captured meanwhile |

### B3 Screenshot folder

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T30 | E | Symlink or path tricks reach other files | User-selected folder only, security-scoped bookmark, regular files only, no symlinks, open once and use the descriptor | None noted |
| T31 | T | A half-written or replaced file is read | Wait for a stable size, then validate | Late or missed import |
| T32 | I | The user assumes a rejected screenshot was deleted | State that the original file is never touched | The plain file stays in the user's folder |

### B4 Disk and B5 Keychain

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T40 | I | Files are read from disk or a backup | AES-GCM for all of A1 to A3, a new nonce per write, subkeys per purpose. No plaintext index or thumbnail | Record count, sizes and file times stay visible |
| T41 | T | Records are modified or swapped | Record ID, field and schema version are authenticated as additional data | Restoring an entire older store is **not** detected |
| T42 | I | The master key is copied | File-based keychain item, not synchronised, wrapped by a Secure Enclave key so that a copied keychain is useless on another Mac | The data protection keychain is unavailable without a provisioning profile. Macs without a Secure Enclave lose the device binding. After an ad hoc signed update macOS asks the user to allow access again |
| T43 | D | The key is lost or damaged | Clear message; a new key is never created silently over existing data | Data cannot be recovered |
| T44 | I | Deleted data survives | Delete ciphertext; "Erase everything" also destroys the key | Backups may keep old ciphertext and, depending on the keychain, an old key |
| T45 | I | Plain temporary files for drag and drop leak | Prefer promised files; `0700` folder, random names, removed after the operation and at launch | Same-user processes may read them briefly; a crash leaves them until the next launch |
| T46 | I | Decrypted data reaches swap or a crash report | Keep plaintext short-lived, no content in assertion messages | Swift cannot guarantee memory is wiped |

### B6 Outbound

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T50 | I | Copying an item sends it to other devices through Universal Clipboard | Write with `currentHostOnly` | Any local app can read the pasteboard |
| T51 | I | Paste goes to the wrong app | Not in the first version: the app only copies, the user pastes | None noted |
| T52 | E | The permission needed to paste is broader than the feature | Not requested in the first version | None noted |
| T53 | I | Export writes plaintext | Explicit user action, destination panel, warning | Exported files are outside the app's control |
| T54 | I | Shelves appear in a screen share or recording | Request exclusion from window capture | Newer capture APIs may ignore it; to be measured |
| T55 | I | Someone uses the unlocked Mac | Optional Touch ID lock | The lock guards the interface, not a hostile process |
| T56 | S | Opening a stored link launches something unexpected | Open only `http` and `https`, on explicit action, with the real host shown | The site itself may be malicious |

### B7 Logs

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T60 | I | Content, queries, names or paths reach a log | Typed allowlist: no free-form string field exists. Leak tests with canary values | System frameworks write their own logs |
| T61 | I | Metadata profiles the user | Size buckets instead of sizes; no source app; the detector type is not logged | Event times show activity |
| T62 | R | An operation ends without a trace | One outcome event per operation: completed, failed or cancelled | A crash leaves an operation without an outcome in the log. Nothing closes it later |
| T63 | T | Logs are altered or grow without limit | `0600`, 14 days, size limit | The same user can edit them; logs are diagnostic, not audit evidence |

### Application and supply chain

| ID | STRIDE | Threat | Control | Residual risk |
|---|---|---|---|---|
| T70 | T | The bundle or a release is altered | Hardened Runtime, signing, notarization, published checksums | Notarization needs a Developer ID certificate |
| T71 | E | Network access is introduced later | No network entitlement; `scripts/verify-bundle.sh` fails the build if one appears | The sandbox does not cover links the user opens in a browser |
| T72 | D | Users stay on a vulnerable version | Security notes and a documented manual update path | **There is no automatic update or notification, by design** |
| T73 | T | Settings are changed to weaken protection | Security settings are stored authenticated; if they fail validation, capture stays off | Same-user malware can still drive the interface |

## 6. Malware running as the same user

The app cannot fully protect against this. Such a process may:

- read the general pasteboard itself, at the same time as the app,
- capture the screen or keystrokes if it was granted those permissions,
- read temporary drag files, delete or roll back the store,
- imitate the app's interface.

The sandbox, Hardened Runtime and keychain access control make it harder to read the key or inject code. They do not make it impossible.

## 7. Permissions and entitlements

| Item | Purpose | Default |
|---|---|---|
| App Sandbox, Hardened Runtime | Isolation | Always on |
| Pasteboard access (system privacy setting) | Capture | Asked for when the user enables capture, where the system enforces it |
| User-selected files, app-scoped bookmarks | Screenshot folder, export | Only after the user chooses |
| Keychain item (file-based, no entitlement) | Master key | On |
| Accessibility / event posting | None | Not requested |
| Network | None | Never |

## 8. Measured in phase 2

macOS 27.3.1, Apple silicon, one Mac. The probe used fake data and did not read the user's clipboard.

| Subject | Result |
|---|---|
| Data protection keychain without a profile | Refused, `-34018`, with both development and ad hoc signing |
| File-based keychain across two builds | Development signing: readable. Ad hoc signing: refused with `-25293` when prompts are disabled |
| Secure Enclave key across two ad hoc builds, sandboxed | Works without an entitlement |
| Changing from development to ad hoc signing | macOS asked the user before opening the existing container |
| XPC peer requirement | A wrong identifier is refused. It must be set per connection: on `NSXPCListener.service()` it crashes |
| Accurate OCR | After a restart: read the fake card number and Turkish text without error in a plain tool, a sandboxed app and the service, about 45 ms once warm. The **first use by a new app identity** starts a system model compilation that can take a minute or more; until it ends OCR fails or hangs. CPU-only mode did not avoid it. Images must not be stored during that time |
| Fast OCR | About 14 ms; reads the fake card number, misreads Turkish letters |
| Pasteboard access of a new app | Reported as always allowed; a read with fake text worked without a prompt |
| Permission to paste into another app | The request returned false, no system dialog was found, and no text was pasted. Behaviour after a manual grant was not tested |
| Folder bookmark | Access survived a relaunch |
| Panel above a full-screen app | Present in the full-screen space, in the status-bar layer |
| Capture exclusion | The panel was on screen but absent from screenshots taken with one capture tool; other tools were not tried |
| Global shortcut, secure-input flag, concealed marker | Work under the sandbox |

Still open: pasting after a manual grant, capture exclusion with other tools.

## 9. Built so far

| Threat | Built | Checked by |
|---|---|---|
| T01, T02 | Marks and ignored apps are checked before content is read. Every app that was in front since the last look counts, and helpers of an ignored app count as that app | Unit tests with a private pasteboard |
| T03, T04, T05 | Change count compared after reading; copies made during secure input, a pause or on another device are never picked up later | Unit tests |
| T06 | Limits for each kind, at most 20 waiting copies and 100 MB. A 20 megapixel picture took 0.33 s and about 690 MB in a test process that also made the picture | Unit tests, one measurement |
| T07 | Only types that the app itself offered are read. macOS also offers plain text made from RTF, and asking for it would parse RTF inside the app. The service accepts five picture formats, checks the pixel count before decoding, and reads RTF and HTML with small Swift readers instead of system parsers | Unit tests with damaged files, self-check with the real service |
| T08 | Everything is off until the user decides on the first screen | Unit tests |
| T10, T12 | Seven kinds of data and own rules; foreign digits, invisible characters and percent signs do not hide a number; own rules stop after 250 ms and then nothing is saved | Unit tests |
| T12 (search) | Searches run away from the interface. A regular expression has at most 500 characters and 1 s for all records, and a newer query cancels it. The search index lives only in memory and is built anew when a record is deleted | Unit tests with hostile patterns |
| T11 | Pictures are saved only after text recognition has worked once, and any error means not saved | Unit tests, self-check with real recognition |
| T13, T14 | Only the checked plain text goes on; the notice names the kind, the log does not | Unit tests |
| T73 | Settings are sealed. Damage keeps capture off. Deleting the file only switches everything off. Putting back an older settings file is **not** detected | Unit tests |
| T20 | Code-signing requirement on both ends, set per connection | Unit tests, self-check with the real service |
| T21, T22 | Size limit, version check, time limit and cancellation for messages; service events pass a gate | Unit tests |
| T30, T31, T32 | Only new files with the mark that macOS puts on screenshots are read, from one folder and with read-only permission. Each file is opened once without following links; type, owner, date and size are checked on the open file, and a file that changes while it is read is tried again later. Any program of the same user can set the mark, so the content passes the same checks as a copied picture. A screenshot is left out if an ignored app was in front in the 15 seconds before | Unit tests with links, pipes and huge files; one real screenshot in the running app |
| Marked pictures | The result is drawn as new pixels, so covered and cut off parts are not in it. It passes text recognition and the search for sensitive data again. The original stays in the archive until the user deletes it, and the editor says so | Unit tests, self-check |
| T40, T41 | AES-GCM with a new nonce, one key per purpose, place authenticated. The database and the picture files hold only sealed data, random IDs and sizes. Swapped, damaged and foreign data is refused | Unit tests that search every file for the plain text |
| T42, T43 | Key wrapped by the Secure Enclave; a missing or damaged key is never replaced | Unit tests, self-check with the real keychain |
| T44 | "Erase Everything" destroys the key first, then the files. Deleted database rows are overwritten (`secure_delete`); picture files are only removed, and what an SSD keeps of them stays encrypted | Unit tests, self-check |
| T46 | Not solved: starts of texts (20,000 characters each), names, notes and tags stay in memory while the app runs, because lists and search need them | None |
| T50 | Copies made by the app carry its own mark, so they are not saved again, and stay on this Mac (`currentHostOnly`). Dragged content is put on the pasteboard for drags when the drag starts (very long texts only when another app asks) and removed from it when nobody takes it. While dragging, and after a drop until the next drag, other apps can read it there. A picture dropped on a folder is written there unencrypted by the app; an existing file is never replaced. What macOS or the other app stores was not measured | Self-check |
| T54 | The shelves and the Library ask macOS to leave them out of captures. The shelves were open and absent from a full-screen screenshot of one capture tool. Settings and the event log are not excluded | One measurement |
| T53 | Export happens only after the user picks a folder, and that window says the files are not encrypted. File names are cleaned, existing files are never overwritten | Unit tests, self-check |
| T45 | No temporary files: dragged content is handed over from memory, or written straight to the folder that the user chose. Windows are not restorable, so macOS stores no window state | Self-check searches every file the app can write for made-up texts, in UTF-8 and UTF-16 |
| T51, T52 | Not built: the app never pastes and asks for no permission to do so | Bundle check of the entitlements |
| T55 | Optional lock (Touch ID or login password), off by default. Locks after 5 minutes without use, when the screen locks or sleeps. Switching it off needs the same proof. Capture goes on. Whoever can delete the settings file also removes the lock. Settings themselves are not locked | Unit tests, self-check with a made-up answer. A person tried the real macOS window |
| T56 | Not built: links are only copied, the app opens none | Source search |
| T61 | Fields are sizes in steps, kind and reason. The app of a copy and the kind of sensitive data are not logged | Unit tests |
| T62 | Three outcome events for each operation | Unit tests |
| T60, T63 | Closed vocabulary, `0600` files, limits on size and age | Unit tests |
| T71 | No network entitlement; source and bundle checks | `scripts/lint.sh`, `scripts/verify-bundle.sh` and its own test |

The parser service is built without the code that reads the key. `scripts/verify-bundle.sh` checks this.
