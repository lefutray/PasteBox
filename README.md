# PasteBox

A small macOS menu bar clipboard history and snippet manager. Swift Package, AppKit with a SwiftUI Preferences window, no dependencies. Requires macOS 13 or later.

## Build and run

```sh
swift run PasteBox            # run from the terminal while developing
scripts/make-app.sh           # build PasteBox.app (ad-hoc signed)
open PasteBox.app
swift test                    # core tests; these also run on Linux
```

PasteBox shows a clipboard icon in the menu bar and has no Dock icon.

## Permissions

- **Accessibility** is needed only to paste automatically (PasteBox posts ⌘V to the app you were using). Grant it in System Settings > Privacy & Security > Accessibility, or use the button in Preferences > General. Without it, choosing a clip or snippet copies it and you paste it yourself.
- Global shortcuts need no permission.
- With `swift run`, macOS asks for Accessibility for your terminal app instead of PasteBox.

## Default shortcuts

| Shortcut | Action |
| --- | --- |
| ⇧⌘V | Clipboard history popup |
| ⇧⌘B | Snippets popup |
| ⌥⌘V | Paste the previous clip (the one before the current clipboard) |
| 1–9, 0 | In an open history menu, pick one of the first ten clips |

## Data

- History: `~/Library/Application Support/PasteBox/history.plist`
- Snippets: `~/Library/Application Support/PasteBox/snippets.json`. Preferences > Snippets can export them to JSON and import files made by Export or by CopyPasteBox's export (its favorites become a "Favorites" folder, its folders keep their names, image clips become image snippets). Imported folders are added next to your existing ones.
- Settings (history size, auto paste, excluded apps) live in the app's user defaults.

Clips marked concealed or transient (as password managers mark them) are never recorded, nor are clips copied while an excluded app is frontmost.

## Limitations

- Shortcuts are fixed and use QWERTY key positions.
- The clipboard is polled every 0.5 s, and the excluded-app check uses whichever app is frontmost at that moment.
- Clips over about 20 MB are skipped, because each change rewrites the whole history file.
- History is stored unencrypted.
- The app is ad-hoc signed, so after each rebuild macOS may stop trusting it for Accessibility. Remove PasteBox from the Accessibility list and add it again.
