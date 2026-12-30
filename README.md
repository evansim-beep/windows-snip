# Snip

A tiny screenshot tool for Mac that works like the Windows Snipping Tool.

Press **Cmd+Shift+S**, drag over part of your screen, and paste it anywhere. Want to draw or add text first? Click the pop-up that appears at the bottom right.

## Why Snip?

The Mac's built-in screenshot tool works, but it takes extra steps if you just want to grab something, mark it up and paste it into a chat, a doc or an AI tool:

| | Mac's built-in (Cmd+Shift+4) | Snip (Cmd+Shift+S) |
|---|---|---|
| Where the screenshot goes | Saved as a file on your Desktop | Copied to your clipboard, ready to paste |
| Files to clean up later | Yes, they pile up | None |
| Marking it up | Click the small thumbnail, then pick a tool | Click the pop-up and start drawing: the pen is ready |
| Adding text | Small text tool | Text boxes you can drag, resize and edit, like in Canva |
| If you just want to paste | Find the file, or remember a different shortcut | Just press Cmd+V |

If you've used the Snipping Tool on Windows, Snip will feel familiar.

## Features

- Copies your screenshot to the clipboard straight away
- Pen in 6 colours
- Text boxes you can move, resize and edit, like in Canva
- Sits in your menu bar and starts when you log in
- Private: Snip sends nothing online and keeps no screenshots on your disk

Works on macOS 11 (Big Sur) or newer.

## Install

You don't need to know how to code. You'll paste a few commands into **Terminal**, an app that is already on your Mac.

### Step 1: Open Terminal

Press **Cmd+Space**, type `Terminal` and press **Enter**.

### Step 2: Get Apple's free tools

Paste this and press **Enter**:

```
xcode-select --install
```

This installs Apple's Command Line Tools. Snip comes as code, and your Mac uses these tools to turn it into an app. You don't need the full Xcode app.

- **If a pop-up appears:** click **Install** and wait for it to finish. It can take 15 minutes or more, depending on your internet. That's normal.
- **If it says they are already installed:** go to Step 3.

To check they're ready, run `swiftc --version`. You should see a version number.

### Step 3: Install Snip

Paste this and press **Enter**:

```
cd ~
git clone https://github.com/evansim-beep/windows-snip.git
cd windows-snip
bash install.sh
```

It may stay on `Building...` for a minute. The message `replacing existing signature` is normal.

It worked if you see `Done.` and a ✏️ in your menu bar at the top right.

### Step 4: Allow screen recording

Your Mac needs your permission before Snip can take screenshots.

1. Press **Cmd+Shift+S** and drag over part of the screen.
2. When your Mac asks, go to **System Settings → Privacy & Security → Screen & System Audio Recording** and turn on **Snip**. On older Macs, this page is called **Screen Recording**.
3. Click **✏️ → Quit Snip**, then open it again:

```
open ~/Applications/Snip.app
```

You can now close Terminal.

## How to use it

1. Press **Cmd+Shift+S** and drag over what you want. Press **Esc** to cancel.
2. Paste it anywhere with **Cmd+V**.

To mark it up first, click the pop-up within 6 seconds (it stays while your mouse is over it), draw or add text, then click **Copy**.

### Editor shortcuts

| Key | What it does |
|---|---|
| **P** | Pen (the default) |
| **T** or the **Aa** button | Text mode |
| **1–6** | Red, blue, green, yellow, black, white |
| **Cmd+Z** | Undo |
| **Cmd+C** or **Copy** | Copy to clipboard and close |
| **Esc** | Close without copying |

### Text boxes (in text mode)

| Do this | To |
|---|---|
| Double-click empty space | Add a text box |
| Click a box, then drag | Select and move it |
| Double-click a box (or press **Return**) | Edit its text |
| Drag a corner dot | Make the text bigger or smaller |
| Drag a side handle | Make the box wider or narrower |
| **Enter** while typing | New line |
| **Ctrl+A** or **Cmd+A** while typing | Select all text |
| **Esc** or click elsewhere | Finish typing |
| Arrow keys (hold **Shift** for bigger steps) | Nudge the selected box |
| **Delete** | Remove the selected box |
| **Cmd +** / **Cmd −** | Bigger or smaller text |

## Updating

```
cd ~/windows-snip
git pull
bash install.sh
```

Updating resets the Screen Recording permission, so repeat Step 4 afterwards.

## Uninstall

```
launchctl bootout gui/$(id -u)/com.snip.app
rm -rf ~/Applications/Snip.app ~/Library/LaunchAgents/com.snip.app.plist ~/windows-snip
```

Then remove Snip from **System Settings → Privacy & Security → Screen & System Audio Recording**.

## License

MIT
