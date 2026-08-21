# Snapmark

A small native Apple Silicon screenshot + markup app for macOS — built as a Lightshot replacement after Lightshot's Intel-only build stopped working on this Mac.

## Features

- Menu bar app (no Dock icon) with global hotkeys, rebindable in **Preferences…**:
  - **⌘⌥5** (default) — drag-select a screen region, then annotate
  - **⌘⌥6** (default) — capture the entire screen (under the cursor) straight into the annotator
- Markup tools: **Select/Move** (with resize handles), **Rectangle**, **Oval**, **Arrow**, **Text**, **Blur/Pixelate** (redact sensitive info)
- Color picker, adjustable size (stroke width / font size / pixelation coarseness), solid or dashed borders
- Selecting an existing shape lets you edit its color/size/border in place, or drag its corner/endpoint handles to resize it
- **Extract Text (OCR)** — one click copies any text found in the screenshot to the clipboard, via the built-in Vision framework (no network call)
- Undo, Save to file, Copy to clipboard
- Last-used tool, color, size, and border style are remembered across launches

### Keyboard shortcuts (inside the annotation window)

| Key | Action |
|---|---|
| `V` | Select / move tool |
| `R` | Rectangle |
| `O` | Oval |
| `A` | Arrow |
| `T` | Text |
| `B` | Blur / pixelate |
| `D` | Toggle dashed / solid border |
| `[` / `]` | Decrease / increase size |
| `Delete` | Remove selected shape |
| `⌘Z` | Undo |
| `⌘S` | Save… |
| `⌘C` | Copy to clipboard (and close) |
| `Esc` | Discard and close |

## Building

Requires only Xcode Command Line Tools (no full Xcode.app needed):

```bash
./build.sh
```

This compiles a release build with Swift Package Manager, assembles `Snapmark.app`, ad-hoc code-signs it, and syncs the result to `/Applications/Snapmark.app`.

Run it with:

```bash
open /Applications/Snapmark.app
```

## Screen Recording permission

macOS requires Screen Recording access for any screenshot tool. The first capture attempt should trigger a system prompt — grant it in **System Settings → Privacy & Security → Screen Recording**, then quit and relaunch Snapmark.

### On a managed (MDM) Mac: the prompt may never appear

On a corporate/IT-managed Mac (e.g. enrolled in Kandji, Jamf, etc.), the automatic permission-request prompt can be silently blocked — `log show` will show `Service kTCCServiceScreenCapture does not allow prompting; returning denied`, and the app never appears in the Screen Recording list to grant manually via a toggle either. This isn't a bug in Snapmark: many MDM security policies block apps from *programmatically requesting* sensitive permissions (to prevent apps from popping surprise consent dialogs), while still allowing a user to *manually* pre-approve an app instead.

The fix: add Snapmark yourself rather than waiting for the prompt.
1. Open **System Settings → Privacy & Security → Screen Recording**.
2. Click the **+** button under the app list.
3. Navigate to and select `/Applications/Snapmark.app`.
4. Toggle it on, then quit and relaunch Snapmark.

This works even though the app is only ad-hoc signed — no need for a paid Apple Developer ID just to get past this. (If you'd rather have IT allow-list it centrally instead — e.g. for a work Mac where you don't want to manage this per-rebuild — that requires the app to be signed with a stable Developer ID identity, since ad-hoc signatures change on every rebuild and can't be pinned to a policy reliably.)

### Ad-hoc signing and rebuilds

Because the app is ad-hoc signed (no paid Apple Developer certificate), its signing identity changes on every rebuild during development. If capture stops working after a rebuild even though the permission looks enabled, reset it and re-grant (re-adding it manually via **+** if the prompt route is blocked, as above):

```bash
tccutil reset ScreenCapture com.snapmark.app
```

Then quit, relaunch, and grant the permission again.

## Project layout

```
Snapmark/
  Package.swift
  Info.plist                        — bundle identity, LSUIElement (menu-bar-only)
  AppIcon.icns                      — app icon (regenerate via IconSource/generate_icon.swift)
  build.sh                          — build + bundle + codesign + sync to /Applications
  IconSource/generate_icon.swift    — standalone script that renders AppIcon.icns's source PNG
  Sources/Snapmark/
    main.swift                      — NSApplication bootstrap
    AppDelegate.swift               — status item, menu, hotkeys, capture orchestration
    HotKey.swift                    — Carbon global hotkey wrapper
    CaptureManager.swift            — CGDisplayCreateImage capture + cropping
    SelectionOverlayWindow.swift    — full-screen drag-to-select overlay
    AnnotationWindowController.swift— editor window (toolbar + canvas)
    AnnotationCanvasView.swift      — drawing, tool behavior, keyboard shortcuts
    ToolbarView.swift               — tool/color/size/border controls
    Shape.swift                     — annotation shape model + rendering
    Pixelator.swift                 — Core Image pixelation for the Blur tool
    TextRecognizer.swift            — Vision-based OCR for the Extract Text button
    Extensions.swift                — small NSImage/NSColor helpers
    Preferences.swift               — UserDefaults-backed persisted settings (tool/color/size/border/hotkeys)
    PreferencesWindowController.swift — the Preferences… window
    HotKeyRecorderControl.swift     — click-and-press control for rebinding a hotkey
```

## Known limitations

- Multi-monitor: captures the display under the cursor at the moment the hotkey fires, not a unified drag across displays.
- No cloud upload/sharing or scrolling capture yet.
- Ad-hoc signed only — fine for personal use on this Mac, but distributing to other people would need a paid Apple Developer ID, notarization, and an auto-update mechanism (e.g. Sparkle).
