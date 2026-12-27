# Manual tests

**English** · [Türkçe](tr/manual-tests.md)

`scripts/test.sh` covers the rest. These need a person or real hardware. Use made-up data only. `--trial --samples` starts a Debug build with its own archive and clipboard.

| Test | Expected | Last result |
|---|---|---|
| Switch on the lock, then open the shelves | macOS asks for Touch ID or the password. Cancel shows nothing | Not done |
| Lock the screen while the Library is open | The Library is hidden and asks again | Not done |
| Open when you log in: switch on, log out and in | The app is in the menu bar | Not done |
| Drop a text card on a text editor and a picture on the Finder | The content arrives | Not done |
| New folder, rename, tag, delete for good, export | Each window asks clearly, Cancel changes nothing | Not done |
| VoiceOver: open the shelves, move, read, copy | Every card and button has a name | Not done |
| Shelves above a full-screen app and on a second display | They open where the pointer is | Not done |
| Choose the screenshot folder, quit, start, take a screenshot | It is saved | Without the restart: works, 2026-12-27 |
| Every editor tool, crop, ⌘Z, save, close without saving | The new picture shows the marks, the original stays | Works, 2026-12-27 |
| Share the screen with a video call while the shelves are open | The other side does not see them | Not done |
