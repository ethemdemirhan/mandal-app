# Security review

**English** · [Türkçe](tr/security-review.md)

Date: 2026-12-27. The author of the code did this review. No independent person has checked it, and it is not a certification. The threats and controls are in [threat-model.md](threat-model.md).

## What was checked

| Subject | How | Result |
|---|---|---|
| Plain text on disk | The self-check searches every file the app can write for made-up texts (UTF-8 and UTF-16) after capture, search, export, drag, editing and the log. A control text proves that the search works | Nothing found in 81 files |
| File modes | Self-check | Nobody else can open the files |
| Network | Entitlements, linked libraries and source | No network entitlement, no network library linked, no network code |
| Entitlements | `scripts/verify-bundle.sh` allows a fixed list | Sandbox and user-selected files. The service has only the sandbox |
| Debug switches | Search in the release program | `--trial`, `--self-check` and the others are not in it |
| Hostile input | Unit tests with damaged, huge and nested files, links, pipes and slow expressions | Refused or stopped |
| Service border | Read again: signing requirement on both ends, size limits, one answer, time limit, cancellation | No finding |
| Unsafe code | Source search | Two `@unchecked Sendable`, one C pointer for SQLite. Each has its reason beside it |
| Dependencies | Package file | None besides macOS |

## Findings

| Finding | Action |
|---|---|
| macOS could store the state of windows | Switched off for all windows that show content |
| The threat model said that an operation left open by a crash is closed later. No code does that | Text corrected |
| The checks stayed in memory after capture had stopped, so an edited picture could still be sent to the archive | Fixed, test added |
| Regular expression searches could time out on a busy Mac | Work divided over processor cores |

## Known limits

- Programs of the same user can read the clipboard themselves. See section 6 of the threat model.
- Text recognition can miss a number in a picture. Its results depend on the version of macOS: macOS 26 reads "İzmir" as "Izmir", macOS 27 reads it correctly. Search finds both.
- Text starts, names, notes and tags are in memory while the app runs, also while it is locked.
- Putting back an older archive or settings file is not detected. Deleting the settings file switches capture and the lock off.
- Without a paid Apple membership there is no Developer ID signature and no notarization.
- There are no automatic updates and no notice about them.

## Measured

One Apple silicon Mac, macOS 27.3.1, unoptimized build, 10,000 texts of 25 words.

| Goal | Result |
|---|---|
| Shelves open in under 100 ms | 43 to 89 ms, ten times |
| Search in under 50 ms | 4 to 5 ms (optimized build, unit test) |
| Idle processor use under 1 % | About 0.15 % over 20 s |
| Memory under 100 MB with closed shelves | 43 MB after the start, 67 MB after opening the shelves ten times |
| App under 20 MB | 4.3 MB (release, both processor types) |

Large pictures need more memory while they are read. That happens in the service.
