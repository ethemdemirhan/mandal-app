# Contributing

**English** · [Türkçe](docs/tr/CONTRIBUTING.md)

Open an issue before a larger change. These are not accepted: network access, telemetry, automatic updates, new dependencies or entitlements without a discussion.

1. Write the test together with the code. For a bug, write the failing test first.
2. Run `scripts/test.sh`. It must pass completely.
3. Never use real clipboard content, card numbers, IDs or keys in tests.
4. Never log content, searches, names or paths. New events and error codes go into `docs/logging.md`.
5. New input, permissions or processes go into `docs/threat-model.md`.
6. Texts of the interface go into the String Catalog in English and Turkish. Files in `docs/` exist in both languages.
7. The product name appears only in `Config/Brand.xcconfig`, never in code.
8. Keep commits small, with one subject each, in English.
