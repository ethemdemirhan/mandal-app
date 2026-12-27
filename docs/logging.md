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
| `kind` | text, link or image |
| `size` | Rough size, such as 1-16KB. An exact size could identify a document |
| `result` | stored or skipped |
| `reason` | Why a copy was skipped, see below |
| `appVersion`, `osVersion` | Version numbers |

## Events

| Event | Level | Message |
|---|---|---|
| `app.started` | INFO | Application started |
| `settings.language_changed` | INFO | Interface language was changed |
| `settings.preferences_changed` | INFO | Log, shelf or shortcut settings were changed |
| `settings.security_changed` | INFO | Protected settings were changed |
| `capture.started` | INFO | New clipboard content was noticed |
| `capture.completed` | INFO | Clipboard content was handled |
| `capture.failed` | ERROR | Clipboard content could not be handled and was not saved |
| `capture.cancelled` | INFO | Handling of clipboard content was cancelled |
| `capture.paused` | INFO | Capture stopped watching the clipboard |
| `capture.resumed` | INFO | Capture started watching the clipboard |
| `ocr_prepare.started` | INFO | Preparation of text recognition started |
| `ocr_prepare.completed` | INFO | Text recognition is ready |
| `ocr_prepare.failed` | ERROR | Text recognition could not be prepared, so pictures are not saved |
| `ocr_prepare.cancelled` | INFO | Preparation of text recognition was cancelled |
| `settings_load.started` | INFO | Loading of protected settings started |
| `settings_load.completed` | INFO | Protected settings are in use |
| `settings_load.failed` | ERROR | Protected settings could not be used, so capture stays off |
| `settings_load.cancelled` | INFO | Loading of protected settings was cancelled |
| `archive.records_damaged` | WARN | Some records could not be decrypted and are hidden. recordCount is their number |
| `archive_access.started` | INFO | Work with the archive started |
| `archive_access.completed` | INFO | Work with the archive is complete |
| `archive_access.failed` | ERROR | Work with the archive failed |
| `archive_access.cancelled` | INFO | Work with the archive was cancelled |
| `unlock.started` | INFO | The user was asked to unlock viewing |
| `unlock.completed` | INFO | Viewing was unlocked |
| `unlock.failed` | WARN | The user could not be verified, so viewing stays locked |
| `unlock.cancelled` | INFO | Unlocking was cancelled |
| `viewing.locked` | INFO | Viewing was locked |
| `search.completed` | INFO | Search is complete |
| `search.failed` | WARN | Search stopped: the expression is not valid or took too long |
| `search.cancelled` | INFO | Search was replaced by a newer one |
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
| `content.scan` | Content was checked for sensitive data |
| `content.save` | Content was handed to the archive |
| `archive.open` | Archive was opened |
| `archive.update` | Records were changed, moved to the trash or deleted |
| `archive.read` | Content of a record was read |
| `archive.export` | Records were written as readable files to a folder the user chose |
| `archive.clean` | Records past their time were removed |
| `archive.erase` | Key, archive and settings were deleted |
| `settings.load` | Protected settings were read and verified |
| `settings.save` | Protected settings were encrypted and saved |
| `picture.decode` | Service decoded the picture and drew it again |
| `picture.read` | Service looked for text in the picture |
| `rich_text.read` | Service took the plain text out of formatted text |
| `xpc.request` | Service request finished |
| `service.check` | Service answered from its own process |

## Reasons for skipping

| Reason | Meaning |
|---|---|
| `concealed` | Marked as secret |
| `transient` | Marked as temporary |
| `auto_generated` | Marked as made by an app |
| `other_device` | Copied on another device |
| `secure_input` | Secure input was on |
| `excluded_app` | The app is on the ignore list |
| `own_content` | Copied by this app itself |
| `kind_off` | The kind is switched off |
| `unsupported` | Unknown format, or files |
| `empty` | No text in it |
| `too_large` | Above the size limit |
| `sensitive` | Sensitive data was found. Its kind is not logged |
| `ocr_not_ready` | Text recognition was not ready |
| `changed` | The clipboard changed while it was read |
| `busy` | Too many copies were waiting |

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
| `FILE_READ_FAILED` | Private data file could not be read | A private file could not be read. |
| `FILE_WRITE_FAILED` | Private data file could not be written | The change could not be saved. Check the free space on your disk. |
| `SETTINGS_DAMAGED` | Protected settings could not be verified, so capture stays off | The protected settings are damaged or were changed from outside. Capture stays off. |
| `SCAN_TIMEOUT` | The check for sensitive data exceeded its time limit, so nothing was saved | The check for sensitive data took too long, so the copy was not saved. |
| `RULE_INVALID` | A rule for sensitive data is not a valid pattern | This rule does not work. Check the regular expression. |
| `SEARCH_TIMEOUT` | Search with a regular expression exceeded its time limit | The search took too long. Use a simpler expression. |
| `CONTENT_TOO_LARGE` | Copied content is larger than the limit for its kind | The content is too large. |
| `CONTENT_UNSUPPORTED` | Copied content has a format that is not accepted | This format is not supported. |
| `CONTENT_DAMAGED` | Copied content is damaged or does not match its declared type | The content is damaged. |
| `OCR_FAILED` | Text recognition failed, so the picture could not be checked | The text in the picture could not be checked. |
| `ARCHIVE_DAMAGED` | Archive database could not be opened or used | The archive cannot be opened. Nothing was changed. |
| `ARCHIVE_TOO_NEW` | Archive was made by a newer version of the app | The archive was made by a newer version. Update the app. |
| `RECORD_MISSING` | Record or its data does not exist | This copy no longer exists. |
| `LOG_READ_FAILED` | Log files could not be read | The log could not be read. |
| `LOG_WRITE_FAILED` | Log file could not be written | The log could not be written. |
| `EXPORT_FAILED` | Exported file could not be written | The file could not be saved. Choose a new name or another folder. |
| `SERVICE_CRASHED` | Parser service stopped before it finished | The part that reads content stopped unexpectedly. |
| `SERVICE_TIMEOUT` | Parser service did not finish within the time limit | Reading the content took too long and was stopped. |
| `SERVICE_PROTOCOL_ERROR` | Parser service sent or received an invalid message | The part that reads content gave an invalid answer. |
| `UNLOCK_FAILED` | The user could not be verified, so nothing was shown | You could not be verified, so nothing was shown. Try again. |
| `INTERNAL_ERROR` | An unexpected internal error stopped the operation | Something unexpected went wrong. |
