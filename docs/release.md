# Release

**English** · [Türkçe](tr/release.md)

1. Set `MARKETING_VERSION` in `Config/Shared.xcconfig` and add the version to `CHANGELOG.md`, in both languages.
2. Run `scripts/test.sh` and go through [manual-tests.md](manual-tests.md).
3. Run `scripts/package.sh`. It builds, checks the bundle inside the image and writes the image and its SHA-256 checksum to `dist/`.
4. Install the image on a Mac or user account that never had the app and start it.
5. Install it over the previous version and check that old records open.
6. Create the tag and the GitHub release, with the image, the checksum and the note that the app is not notarized.

The script always signs ad hoc. A free development certificate would put the name and e-mail address of its owner into every download. The checksum shows damage. It does not prove who made the file.
