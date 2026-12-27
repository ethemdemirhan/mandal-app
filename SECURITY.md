# Security policy

**English** · [Türkçe](docs/tr/SECURITY.md)

## Reporting a problem

Please do not open a public issue. Use **Security → Report a vulnerability** on the GitHub page of this project. Do not send real clipboard content, keys or numbers.

Helpful: what an attacker could do, the steps with made-up data, the versions of the app and macOS, and the trace ID from the event log.

This is a small project, so there is no promised response time. Please allow time for a correction before you publish details.

## Supported versions

Only the newest version gets corrections. The app cannot look for updates, because it has no network access. Watch the releases on GitHub.

## Especially interesting

- Sensitive data that is saved although its check is on
- Clipboard content, names or searches in a log or in an unencrypted file
- Content that makes the app or its service run foreign code or leave the sandbox
- Any network connection
- A way around the lock in the interface of the app

Limits that are already known are in the [threat model](docs/threat-model.md) and the [security review](docs/security-review.md).
