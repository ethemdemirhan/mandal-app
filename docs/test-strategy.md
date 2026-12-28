# Test strategy

**English** · [Türkçe](tr/test-strategy.md)

`scripts/test.sh` runs all of this in about a minute. It runs on the developer's Mac before each release; there is no automatic run on GitHub.

| Part | What it proves |
|---|---|
| Source rules (`lint.sh`) | No network code, no `print`, no ignored errors, allowed imports only |
| Product name (`check-brand.sh`) | The name is in one file |
| Unit tests | Rules of each module, with private clipboards, temporary folders and made-up data |
| Release (`verify-bundle.sh`) | Signature, sandbox, entitlements, libraries, no user path. `test-verify-bundle.sh` breaks copies on purpose and expects a refusal |
| Self-check | The built app with the real keychain, Secure Enclave, service, text recognition, archive, shelves, export, editor and lock. At the end it searches its files for plain text |

- A bug gets a test that fails first.
- Tests use invented numbers that pass the checksum, never real ones.
- What needs a person is in [manual-tests.md](manual-tests.md).
