# Decisions

**English** · [Türkçe](tr/decisions.md)

| Decision | Reason |
|---|---|
| No network, no automatic update | Copied content must not be able to leave through the app. The price: users must look for new versions |
| No automatic pasting | macOS wants a broad permission for it. Enter copies, the user pastes |
| Plain text only | What was checked is exactly what is saved |
| Pictures are saved only after text recognition worked | Otherwise a picture could not be checked |
| Pictures are stored as pixels | Showing them needs no picture decoder in the app |
| A separate service reads pictures, RTF and HTML | Hostile files meet a process without the key and without file access |
| File-based keychain and Secure Enclave | The data protection keychain needs a paid membership |
| Search index only in memory | A stored index would be another copy of the content |
| The lock protects viewing only | Saving must go on, so the key stays in memory |
| Screenshots come from a folder, macOS settings stay untouched | The sandbox does not allow more |
| Neutral identifiers that never change | A new product name must not lose data or permissions |
