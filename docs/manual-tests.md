# Manual tests

**English** · [Türkçe](tr/manual-tests.md)

These need a person. `scripts/test.sh` covers the rest. All of them take about 20 minutes. The order does not matter, but do **Preparation** first.

Do not copy real passwords, card numbers or private things. Use made-up texts such as "test one".

## Still to do

These are left for the latest version (0.1.1).

- [ ] **The shelves cover the screen.** Open them, then click an empty place. They must close.
- [ ] **Dragging out of the full-screen shelves.** Test 4 below. When a card leaves its shelf the shelves must fade, and the card can be dropped on the desktop or a document behind them.
- [ ] **VoiceOver** (optional). Test 9 below.
- [ ] **Screen sharing.** Test 8 below.

## Preparation

1. Run `scripts/package.sh` if there is no `dist` folder. Open the `.dmg` file in `dist`.
2. Drag the app to **Applications** and open it there. If macOS asks something, read it and allow it if you agree.
3. The window "Choose what to save" appears. Switch on all three, then choose **Done**.
4. The app has no Dock icon. A small **clipboard icon** appears in the menu bar at the upper right. Everything starts there.
5. Write "test one" and "test two" in TextEdit and copy each with ⌘C. Also copy any picture.

| To do this | Do this |
|---|---|
| Open the shelves | Press **Control (⌃) + Option (⌥) + V** together, or clipboard icon > **Open Shelves**. A window comes down from the top with your copies as cards |
| Close the shelves | **Esc**, or the same keys again |
| Open the Library | Clipboard icon > **Library…** |

You are ready when the shelves show the card "test one".

## 1. Lock (Touch ID)

1. Clipboard icon > **Settings…** > **Privacy**. Switch on **Touch ID or password before showing saved content** and confirm.
2. Lock the screen with **Control + Command + Q** and log in again.
3. Open the shelves.

- [ ] macOS asked for the fingerprint or password before any card was visible.
- [ ] After **Cancel** no card was visible.
- [ ] After confirming, the cards appeared.

## 2. The Library hides when the screen locks

Keep the lock of test 1 on.

1. Open the Library and leave it open.
2. Lock the screen with **Control + Command + Q** and log in again.

- [ ] The Library window is gone.
- [ ] Opening it asks for the fingerprint or password.

Switch the lock off again if you like. That asks too, which is correct.

## 3. Open at login

1. **Settings…** > **General** > switch on **Open when you log in**. If a note appears, allow it where the note says.
2. Save your work. Apple menu > **Log Out**, then log in again.

- [ ] The clipboard icon appeared by itself.
- [ ] The shelves still have the old cards.

## 4. Drag a card

1. Open an empty TextEdit document in the lower half of the screen.
2. Open the shelves, drag the card "test one" into the document.
3. Open the shelves again and drag a picture card to the desktop.

- [ ] The text is in the document.
- [ ] The picture is a file on the desktop and opens.

## 5. Folder, tag, delete, export

In the Library:

1. Choose **New Folder…** on the left and name it "Test".
2. Right-click a card > **Move to Folder** > Test.
3. Right-click it > **Tags** > **New Tag…**, enter "important".
4. Right-click a card > **Export…** and choose a folder.
5. Right-click "test two" > **Delete**. Open **Trash** on the left, right-click the card > **Delete for Good…**

- [ ] The folder and the tag are on the left and contain the card.
- [ ] The exported file is in the folder and opens.
- [ ] Deleting for good asked first. **Cancel** kept the card.
- [ ] After confirming, the card was gone.

## 6. Screenshot folder

1. **Settings…** > **Capture** > **Choose Folder…**. Choose where macOS puts screenshots. If you never changed it, that is the Desktop.
2. Quit the app from the clipboard icon and open it again.
3. Take a screenshot with **Command + Shift + 3**. Wait about 15 seconds, then open the shelves.

- [ ] The screenshot is on the **Pictures** shelf.
- [ ] The file is still in its folder.

If it is missing, the menu of the clipboard icon says why the last copy was not saved. Leaving it out is correct if something like a card number was on the screen.

## 7. Full screen and second display

1. Make any app full screen with its green button and press ⌃⌥V.
2. With a second display, move the pointer there and press ⌃⌥V.

- [ ] The shelves opened above the full-screen app.
- [ ] They opened on the display with the pointer.

## 8. Screen sharing

1. Share your screen in a video call and ask the other person what they see.
2. Open the shelves.

- [ ] You see the shelves, the other person does not.

## 9. VoiceOver (optional)

1. Switch it on with **Command + F5**. On a keyboard with Touch ID, hold Command and press Touch ID three times.
2. In **Settings…** > **General** > **Shortcut**, choose one without ⌃⌥, because VoiceOver uses these keys itself.
3. Open the shelves, move with the arrow keys, then move the pointer over the cards. Copy with Enter. Switch VoiceOver off the same way.

Expected: it reads the kind of the card and the text on it, such as "Text, test one". For a picture it says "Picture" and, if there is one, its name or the text in it. If it reads nothing under the pointer, VoiceOver Utility > Navigation is set so that the pointer does not move the VoiceOver cursor.

- [ ] Every card reached with the arrow keys was read aloud.
- [ ] The card under the pointer was read aloud.

## If something goes wrong

Write down the number of the test and what you saw, with the text of any error window.

## Done before

| Test | Result |
|---|---|
| Screenshot folder without opening the app again | Works, 2026-12-27 |
| Every editor tool, crop, ⌘Z, save, close without saving | Works, 2026-12-27 |
| 1, 2, 4, 5, 7 | Work, 2026-12-27, tried by a real user |
| 6. Screenshot folder | Works, 2026-12-28, also after quitting and opening the app |
| Installing over the earlier version | Works, 2026-12-27, the old cards stayed |
| 3. Open at login | Works, 2026-12-28 |
| With the lock on the Library comes to the front, switches in Settings are blue | Works, 2026-12-28 |
| 8 | Not done yet |

## Found by these tests

| Problem | State |
|---|---|
| Preparation: the first window did not come to the front. With Stage Manager macOS put it at the side | Fixed, tried on screen |
| 1: after Touch ID the shelves opened and closed at once | Fixed, tried with real Touch ID |
| 2: with the lock on, the Library opened behind another app | Fixed, measured with `--accessory --front`. Tried with real Touch ID |
| Switches in Settings that were on looked grey, as if off, until a click | Fixed, same cause: the app did not become active |
| 9: VoiceOver did not read the cards. It could not find the card under the pointer and did not learn which card the arrow keys had reached | Fixed. The card under the pointer was measured through the accessibility interface. Still to be heard by a person |
