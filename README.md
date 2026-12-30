# Snip

A tiny macOS screenshot tool that works like the Windows Snipping Tool.

**Cmd+Shift+S** → drag to select → the screenshot is copied to your clipboard and a toast appears.
Ignore the toast and just paste, or click it to annotate first.

## Features
- Auto-copy to clipboard; nothing is saved to disk
- Pen annotations in 6 colours (keys 1–6)
- Canva-style text boxes (Aa mode): double-click to add or edit, click to select, drag to move,
  corner dots to resize, side handles to change width, Enter for a new line, Ctrl/Cmd+A to select all
- Cmd+Z undo, Cmd+C copy & close, Esc to close
- Runs in the menu bar and starts at login

## Install
Requires macOS with the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/evansim-beep/windows-snip.git
cd windows-snip
./install.sh
```

Then press Cmd+Shift+S and allow **Screen Recording** when macOS asks.

## Uninstall
```bash
launchctl bootout gui/$(id -u)/com.snip.app
rm -rf ~/Applications/Snip.app ~/Library/LaunchAgents/com.snip.app.plist
```

## License
MIT
