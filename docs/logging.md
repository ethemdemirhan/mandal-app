# Logging

**English** · [Türkçe](tr/logging.md)

The log is in `~/Library/Containers/<bundle id>/Data/Library/Logs/Events/`, in files named `events-YYYY-MM-DD-NNN.jsonl`. The folder has mode `0700`, the files `0600`. A new file starts at 5 MB or on a new day (UTC). Files are kept for 14 days. Both can be changed in Settings. The same events go to the system log.

To follow one operation, search for its trace ID in the Event Log window or run `scripts/trace.sh <traceId>`. The terminal may need Full Disk Access.

Every text value comes from a closed enum (`Vocabulary.swift`, `ErrorCode.swift`). No field can hold clipboard content, OCR text, a query, a file name, a path or a user name. Adding a field is a privacy decision.

## Fields

| Field | Meaning |
|---|---|
| `schemaVersion` | Format version, now 1 |
| `timestamp` | UTC time with milliseconds |
| `level` | DEBUG, INFO, WARN or ERROR |
| `event` | Name from the table below |
| `message` | Fixed text of the event, step or error code |
| `component` | Part of the app |
| `traceId` | Joins everything that belongs to one operation |
| `spanId`, `parentSpanId` | Position of a step inside the operation |
| `step`, `outcome` | Step and its result: ok, failed or cancelled |
| `errorCode` | Reason of a failure |
| `durationMs` | Duration in milliseconds |
| `recordCount` | Number of affected log records |
| `appVersion`, `osVersion` | Version numbers |

## Events

| Event | Level | Message |
|---|---|---|
| `app.started` | INFO | Application started |
| `settings.language_changed` | INFO | Interface language was changed |
| `settings.log_changed` | INFO | Size or storage time of the log was changed |
| `check.started` | INFO | Self check started |
| `check.completed` | INFO | Self check completed |
| `check.failed` | ERROR | Self check failed |
| `check.cancelled` | INFO | Self check was cancelled |
| `step.finished` | INFO | Step finished |
| `service.event_rejected` | WARN | A log event from the service was rejected because it was not valid for this request |
| `log.records_dropped` | WARN | Earlier log records could not be written and were dropped |

Every operation ends with exactly one result event: `completed`, `failed` or `cancelled`.

## Steps

| Step | Message |
|---|---|
| `key.load` | Key was read from the keychain or created |
| `key.erase` | Key was removed from the keychain |
| `record.seal` | Data was encrypted |
| `record.open` | Data was decrypted and verified |
| `xpc.request` | Service request finished |
| `service.check` | Service answered from its own process |

## Error codes

Codes are permanent and are never used again for something else.

| Code | Message in the log | Text in the app |
|---|---|---|
| `KEY_MISSING` | Stored data exists but its key is not in the keychain | The key to your archive is not in the keychain. Without it the archive cannot be opened. |
| `KEY_DAMAGED` | The key in the keychain is damaged or belongs to another Mac | The key to your archive is damaged or belongs to another Mac. |
| `KEY_ACCESS_DENIED` | The keychain did not allow access to the key | macOS did not allow access to the key. Open the app again and allow access. |
| `KEY_STORE_FAILED` | The keychain could not complete the request | The keychain could not complete the request. |
| `RECORD_DAMAGED` | Encrypted data was changed, damaged or sealed for another place | This item is damaged or was changed, so it cannot be opened. |
| `RECORD_SEAL_FAILED` | Data could not be encrypted | The item could not be encrypted, so it was not saved. |
| `LOG_READ_FAILED` | Log files could not be read | The log could not be read. |
| `LOG_WRITE_FAILED` | Log file could not be written | The log could not be written. |
| `EXPORT_FAILED` | Diagnostics file could not be written | The file could not be saved. Choose a new name or another folder. |
| `SERVICE_CRASHED` | Parser service stopped before it finished | The part that reads content stopped unexpectedly. |
| `SERVICE_TIMEOUT` | Parser service did not finish within the time limit | Reading the content took too long and was stopped. |
| `SERVICE_PROTOCOL_ERROR` | Parser service sent or received an invalid message | The part that reads content gave an invalid answer. |
| `INTERNAL_ERROR` | An unexpected internal error stopped the operation | Something unexpected went wrong. |
