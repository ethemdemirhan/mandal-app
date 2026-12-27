# Architecture

**English** · [Türkçe](tr/architecture.md)

```
App (menu bar, windows)
 ├─ Localization   interface texts, English and Turkish
 ├─ FileSecurity   master key, encryption
 ├─ ServiceBridge  XPC client ──► parser service (separate process, own sandbox)
 ├─ PeerTrust      code-signing requirement for both ends
 ├─ Observability  trace, log files, log reader
 └─ Core           error codes and shared types
```

`Capture`, `Storage` and `Search` are added in the phases that need them. Feature modules never import each other. `App` connects them.

## Rules

- `Core` depends on nothing. `Observability`, `Localization` and `FileSecurity` depend only on `Core`.
- The parser service links only `Core`, `Observability`, `PeerTrust` and `ServiceBridge`. It has no code that reads the key.
- Errors cross module borders only as `CodedError`. System error texts are dropped, because they may contain paths.
- Every operation has one `traceId`. Each step is a child span with one `step.finished` event. See [logging.md](logging.md).

## Key and encryption

1. The first use creates a random 256-bit master key.
2. A Secure Enclave key of this Mac wraps it. The keychain holds only the wrapped form.
3. Each purpose (content, details, thumbnail, settings) uses its own key derived with HKDF.
4. AES-GCM seals each value with a new nonce. Purpose, record ID and schema version are authenticated, so a value cannot be moved.

On a Mac without a Secure Enclave the keychain holds the master key itself. If encrypted data exists but the key is missing, the app reports it and never creates a new key.

## Checks

`scripts/test.sh` runs everything: source rules, product name, unit tests, release bundle and a self-check with the real keychain, Secure Enclave and XPC service. `App --picture <settings|log> <en|tr>` in a Debug build writes a picture of a window.
