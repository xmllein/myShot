# Changelog

All notable changes to **myShot** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- **Capture's default hotkey is `⌥A`** for new installs and after *Restore Default Hotkeys*; the other defaults stay on `⌃⇧`. While it is set, `⌥A` cannot type å. Updating keeps the hotkeys you have.

## [1.1.2] - 2026-12-26

### Fixed
- **Auto-Redact & annotation editing**: Auto-Redact now detects secrets in JSON, settings pages, and addresses, and reports when it cannot read an image; text and stamps support side handles, undo works while typing, `⇧`-dragging from a window behaves cleanly, and dragging or resizing annotations no longer jumps; annotations are never drawn twice without the original image.
- **Recording & audio reliability**: a disconnected microphone automatically reconnects, mono/one-sided microphones play on both channels, and delayed audio catches up; frames a busy encoder could not accept are kept rather than dropped, failed writes on a still screen are reported, and keystroke overlays say when keystrokes cannot be shown.
- **Scrolling capture, OCR & export accuracy**: scrolling captures leave keyboard input to other windows, warn when stitching loses its place, and prompt for a stitchable area; OCR preserves line order in long captures and retries after failures; framed window exports no longer leak content behind rounded corners, watermarks apply across multi-window captures, and failed clipboard copies are reported.
- **Unsaved work protection & app feedback**: capture hotkeys, `O`, `S`, `W`, opening QR links, `Esc` in scrolling capture, closing *Recognize Text*, and quitting now confirm before discarding annotations, scrolling captures, or edited text; *Open Image*, update checks, and *Capture Last Area* explain when they cannot proceed, quitting finishes active trims first, history preserves scrolling captures read for text and clears in-progress writes cleanly, and Retina images pin at their native size.

## [1.1.1] - 2026-12-24

### Fixed
- **Annotation, Auto-Redact & Magnifier accuracy**: magnifiers now enlarge the redacted mosaic rather than revealing what it hides; Auto-Redact only treats opaque mosaics covering the text as already redacted; arrow heads and step numbers stay aligned; clicking `✕` while typing keeps the text and asks before closing; text displays at its drawn opacity, selecting small text no longer overrides the next size, undone styles stay undone in the toolbar, and editing windows no longer steal keyboard focus on hover.
- **Recording resilience, GIF timing & controls**: paused recordings resume with the current screen immediately; GIF export excludes paused duration and preserves accurate 30 fps frame timing; failed recordings keep playable portions, displays larger than 4K record cleanly, and odd dimensions no longer blur; `Esc` stays scoped to the focused window, lost/unplugged cameras and microphone changes are reported clearly, and quitting waits for long GIF exports while cleaning up aborted startups.
- **Capture, OCR & History safety**: delayed captures can be cancelled during countdown; saving from a floating thumbnail updates history status; multiple recordings can be trimmed without blocking each other; *Capture Window Under Cursor* ignores open overlays and captures full-screen windows instead of windows behind them; `⇧`-clicked multi-window selections explain unsupported actions; OCR keeps recognized text in history when closed early or changing language and preserves display scale; quitting keeps the last capture and never overwrites unreadable files.

## [1.1.0] - 2026-12-23

### Changed
- **History window keyboard navigation & polish**: `⌘F` jumps to the search box and `Return` moves back to results; arrow keys in Quick Look step through history; `⇧`-arrows extend/shrink selection from the anchor; filters with no matches offer *Show All* instead of showing "No History Yet"; saving an entry records its file for Finder & the *Saved* filter; batch exports report failures instead of silently skipping them.
- **Recognize Text & floating thumbnail polish**: manually edited text can be restored after re-reading with another language; deleting all text keeps the editor open instead of swapping to "No Text Detected"; copy/merge buttons disable on whitespace-only text; a thumbnail that appears under the pointer waits instead of fading out, and is accessible as a button to VoiceOver.
- **Recording bar & session polish**: the display stays awake while recording; recordings of an hour or more show hours; after clicking Stop the bar shows *Saving…*; switching between MP4/MOV/GIF preserves your chosen frame rate (including 60 fps); unplugged microphones fall back to the system default without forgetting your choice.
- **Settings polish**: custom imported/hand-edited values in Delay, Thumbnail time, History size, GIF width, and Countdown pickers are preserved instead of appearing blank; *Reset All Tools* supports *Undo*; *Hotkeys → After Selecting* lists `L U F Z K`; pin opacity moves in 5% steps.

### Fixed
- **Re-editing keeps full resolution, transparency, and annotation sizes**: exporting from the editor renders from the source image rather than the scaled preview canvas, preserving every pixel of long captures and alpha transparency, and keeping stroke widths, step numbers, mosaic blocks, text, stamps, and ruler labels at their true size.
- **Exporting waits for Auto-Redact**: copying, saving, pinning, or recognizing text while Auto-Redact is still scanning now waits for it to finish instead of exporting unredacted.
- **Recording audio & crash resilience**: fixed audio crackle on loud sound (continuous soft clipping); microphone capture recovers when an audio device disconnects or changes format without crashing on retry; MOV recordings write movie fragments so crash-interrupted recordings remain readable, while MP4 finishes unfragmented for broader player compatibility; discarding a recording works reliably in sandboxed builds.
- **Capture & editor safety**: opening another image no longer closes an editor with unsaved changes; the editor's close button asks before discarding changes; pressing a capture hotkey twice quickly opens one capture instead of stacking two.
- **Pins, last area & image DPI**: *Reopen Closed Pin* restores all pins closed by *Close All Pins*; exporting from the editor no longer overwrites *Capture Last Area* with editor window coordinates; scrolling captures, pins, dragged thumbnails, and history images preserve their DPI/scale.
- **Data resilience**: a single damaged history entry or watermark preset no longer wipes out the entire history or all presets; unreadable index/settings files are moved aside rather than overwritten, and their images are preserved on disk.

## [1.0.9] - 2026-12-19

### Added
- **Line tool (L)**: a straight line with no arrowhead. ⇧ snaps it to 45°, and its ends can be dragged after drawing, like an arrow's.
- **Filled rectangles and ellipses**: *Filled* in their options fills the shape with the color at the set opacity, for blocking out an area or making a colored badge.
- **Pixel ruler (U)** (#17): a line with end ticks and its length in the image's pixels, plus width × height when it is diagonal. It measures the same when re-edited from history, pinned, or exported.
- **Spotlight (F)**: dims everything outside the drawn areas; several spotlights share one backdrop, and *Dim* sets how dark it is. A spotlight is picked by its edge, so what it shows can still be clicked.
- **Magnifier (Z)**: a round lens that shows the area under it enlarged 1.5×, 2×, 3×, or 4×, with a border in the chosen color and width.
- **Emoji stamps (K)**: click to place ✅ ❌ ⚠️ ❓ ❗️ ⭐️ 👍 👎 👉 🔥 💡 ❤️; *Size* or the scroll wheel sets how big.
- **Text fonts and outline**: text can use the system, rounded, serif, or monospaced font, and *Outline* draws it with a contrasting edge so it reads over any background.
- **Choose the toolbar's tools**: *Settings → Annotate → Toolbar* has a checkbox per tool. Unchecked tools move into a *More Tools* button at the end of the tools (which shows the tool in use when it is one of them); their keys still work. The ruler, spotlight, magnifier, and stamps start there.
- **Toolbar appearance**: *Always Dark* (as before) or *Match System*, for the capture and pin toolbars.
- **Open Image…** in the menu bar menu opens an image file in the editor, to annotate it and then copy, save, or pin it (T) as with a capture. myShot is also offered under *Open With* in Finder for images. A Retina capture saved at 144 dpi opens at its on-screen size.
- **Per-tool defaults** in *Settings → Annotate*: pick a tool and give it its own default color and width, such as a blue arrow and a red rectangle; *Default* follows the color and width above. Highlights starting yellow and magnifiers white, which were rules you could not see, are shown there and can be changed. *Reset All Tools* puts them back.
- **The scroll wheel says what it changed**: a note by the pointer shows the new width, text size, redaction size, stamp size, or dim while scrolling, and says so when a highlight or step number has a fixed size instead of seeming to do nothing.

### Changed
- **Copying a color before selecting keeps the capture open.** H, ⇧H, R, and C copy the color under the pointer and say so by the pointer; Esc leaves as always. R and H are also the rectangle and highlight keys, and one pressed a moment before dragging a selection used to end the capture.
- **Each tool keeps its own color and width.** Changing the color of the rectangle no longer changes the arrow's; highlights start yellow and magnifiers start with a white border. With *Remember the last style* on, each tool's style is kept for the next capture. Pins remember per tool while they are open.

## [1.0.8] - 2026-12-18

### Added
- **Undo for importing settings and restoring defaults**: the note at the bottom of Settings has *Undo* for 10 seconds after *Import…*, *Restore Defaults…*, and *Restore Default Hotkeys…* (which puts back only the hotkeys). The settings an import or a reset replaced are also kept as `config.backup.json` next to `config.json`.

### Changed
- **Pins annotate with the same options as the capture toolbar.** Under a pin's tools is the capture toolbar's options row: *Size* and *Opacity*, text sizes with the 14 / 20 / 28 / 40 presets, the 10-color palette and *Custom Color…*, and each tool's own choices: *Curved Arrow*, *Rounded* rectangles, *Mosaic* or *Frosted* with their size and opacity, and *Bold* and *Background* for text. Pins used to offer three stroke widths and the palette, and always drew 18 pt bold text on a backdrop and the same fine mosaic.
- **Tool keys work in pins.** While annotating a pin, V R E A P M H X N pick a tool, as they do while capturing. A still starts annotating; once annotating, A picks the arrow, and Esc or ✓ ends annotating. C, G, the arrow keys, ⌘C, and ⌘S work as before.
- Pins start annotating with the color, width, font size, and mosaic set in *Settings → Annotate*.
- **Esc no longer throws annotations away in one press.** With annotations drawn, the first Esc (or ✕) says how many would be lost; a second one within a few seconds discards them. Drawing anything in between asks again. When re-editing from history, the same goes for unsaved changes.
- **Settings warns about ⌥ and a letter as a hotkey**: such a hotkey keeps working, but it stops characters such as å and ß from being typed in any app, so its row shows a warning that suggests ⌃ or ⌘. Hotkeys kept from before 1.0.7 show it too.
- The annotation options no longer show sliders that change nothing: no *Size* for step numbers (a fixed-size disc), and no *Size* or *Opacity* for highlights (a fixed see-through fill).
- *Import…* in *Settings → Advanced* says why a file could not be read (permissions, a file that went away) instead of always calling it not a myShot settings file.

### Fixed
- Step numbers keep the opacity set in the toolbar when copied, saved, or pinned; they were drawn see-through in the capture but solid in the image.
- **Scrolling capture no longer misaligns its seams.** It used to match one band of about 140 rows and always picked some shift, so a hover highlight under the auto-scroll cursor, a blinking caret, or an animation was stitched as a scroll and left a repeated or skipped strip; repeating rows could also match one row off. Each frame is now matched by the rows that moved: a shift counts only when the changed rows agree on it, so changes in place are ignored. Pages that scroll by fractions of a pixel still use the old band matching, which now gives up instead of guessing when nothing matches clearly.
- A sticky footer taller than the bottom 18% of the selection appears once at the end, instead of once per strip.
- A scroll that jumps past everything seen before is not stitched across the gap; scroll back up a little and the capture carries on.

## [1.0.7] - 2026-12-18

### Added
- **Discard a recording while it runs**: the trash button on the recording bar, or `Esc`, asks *Discard this recording?* in the bar itself; *Discard* deletes it, *Keep* (or `Esc` again) goes on recording.
- *Settings → Capture → Detect QR codes and barcodes* turns off the tip that appears above a selection holding a code.

### Changed
- **New default hotkeys take no typed character**: *Capture* `⌃⇧A`, *Recognize Text* `⌃⇧O`, *Start / Stop Recording* `⌃⇧W`, and *Pin from Clipboard* `⌃⇧S`. The old defaults were `⌥` and a letter, which types characters such as å, ß, and ø that a global hotkey took away. *Capture Last Area*, *Capture Window Under Cursor*, *Delayed Capture*, and *History* have no hotkey by default now; set them in *Settings → Hotkeys*. Updating keeps the hotkeys you have; *Restore Default Hotkeys…* switches to the new ones.
- **One name for text recognition**: the menu bar, *Settings → Hotkeys*, the welcome window, the Shortcuts action, and the Raycast script say *Recognize Text* (识别文字), as the capture toolbar and pins already did, instead of *Capture Text (OCR)*.
- **The scrolling capture bar puts Cancel at the far left**, away from Copy, as the capture toolbar does, so a slightly missed click on Copy no longer throws a long capture away. Its red dot, which read as recording, is now the scrolling capture symbol.
- **Update Available shows the whole release notes** as plain text in a scrolling box, instead of the first 360 characters with their Markdown marks (`##`, `**`).
- **GIF offers 15 and 30 fps** in *Settings → Recording*, as the recording bar already did. A GIF frame lasts at least 0.02 s, so 60 fps played at 50; a GIF set to 60 fps records at 30.
- The capture overlay's key sheet (`?`) says which color format each key copies: `H` #HEX, `⇧H` HEX, `R` rgb().

### Fixed
- The Stop button's tooltip no longer ends in empty parentheses when *Start / Stop Recording* has no hotkey.
- VoiceOver says which annotation tool is in use, whether Beautify is on, and whether the *More* row is open in the capture toolbar, and which device frame, backdrop, and color are chosen in Settings. The watermark colors in *Settings → Beautify* have names.

## [1.0.6] - 2026-12-17

### Fixed
- **Enter Size… no longer freezes the capture.** Its dialog opened under the capture overlay, out of sight, and held every click and key until it was answered. The width and height fields are now in the size row itself: Return applies, Esc goes back to the ratios and common sizes, Tab moves between the two fields.
- **Save As… (⌘⇧S) during a capture** puts the capture aside while the save panel is open, so the panel can't open under it and freeze the screen. Cancelling brings the capture back, annotations and all.
- **Check for Updates…** shows its answer once nothing is being captured. A capture started while the check was running used to cover the answer and freeze.
- **A capture hotkey pressed while a dialog or a save or open panel waits for an answer** brings that dialog forward with a beep instead of opening a capture over it that could not be clicked or typed into.

## [1.0.5] - 2026-12-17

### Added
- *Capture Full Screen* as a Shortcuts action and a Raycast script command (`capture-fullscreen.sh`).
- **Input Monitoring** in *Settings → General → Permissions*, which keystroke highlights need. It used to be listed under Accessibility.
- **Search in Settings finds the setting**, not just the page: the page scrolls to the first match and tints every setting the search names (“countdown”, “水印”, “pip”). Picking another page in the sidebar while searching opens on its match.
- Notes that point to another page are links now: *Change* next to the delayed capture’s wait, *Where recordings are saved…* on *Recording*, and *Annotation keys…* / *Pin keys…* open that page, scroll to the setting, and tint it for a moment.
- *Settings → Output → File name* says which characters a file name can’t hold (`/`, `:`, …) and that they become `_`, before a capture is saved with a name that differs from the template.

### Changed
- **Monochrome template menu bar icon**: matches macOS light/dark menu bars natively.
- **Settings → General** starts with startup, language, permissions, and updates; the privacy summary moved to the bottom. Optional permissions that are off (Accessibility, Input Monitoring, Microphone, Camera) show a gray *Off* instead of an orange warning; only Screen Recording, which captures need, is shown as a problem.
- **The delayed capture's wait** is set on *Settings → Capture*, with the other capture options; the Hotkeys page shows it next to *Try*. *Restore Default Hotkeys…* asks first.
- **The Beautify preview stays in view**: the sample sits above the settings instead of scrolling away with them, so a backdrop or watermark change is seen as it is made. *Hide* folds it for more room (remembered).
- File name tokens in *Settings → Output* go where the cursor is in the file name, with a `_` only when the text in front needs one; with the field not being edited they go at the end as before.
- Settings has no button to fold its sidebar away (macOS 14 and later). Row labels use sentence case throughout (*Save location*, *Keys while capturing and in pins*, *Restore defaults*).
- **Both save folders on Settings → Output**: *Save recordings to* moved there from *Recording*, next to *Save location*. Folders show with `~` for the home folder (the full path on hover), and a recordings folder goes back with *Same as Captures*.
- The pin opacity preview in *Settings → Pin* shows a pin over a window, so what shows through is visible.
- Watermark presets mark the one the watermark matches now, and deleting one asks first.
- **Settings → Hotkeys** opens on the hotkeys that can be changed; the fixed keys for capturing and pins are folded under *Keys while capturing and in pins* (*Show* / *Hide*, remembered), and shown while searching Settings.
- Watermark presets can be renamed (right-click a preset).
- *Settings → Advanced* links to the Raycast scripts on GitHub, since a DMG or Homebrew install has no copy of the repository. *Check for Updates* is no longer repeated on the About page; it is under *General → Updates*.
- The capture toolbar’s *More* row is grouped: other capture modes (Scrolling Capture, Record), changes to this capture (Size, Auto-Redact), and other ways to finish (Recognize Text, Save As).
- Pin, recording, and scrolling-capture bars use the same words as the rest of myShot: *Copy* on the scrolling-capture bar, *Start Recording* and *Stop and Save* on the recording bar, *Allow…* instead of *Grant Access*, *Show keystrokes and clicks*, *Click-Through: On*, and macOS-style English throughout. Messages that send you to System Settings name the pane the same way (System Settings › Privacy & Security › …; Login Items under General).
- Interface text: Chinese and English say the same thing everywhere (the countdown says *About to capture* / *About to record*; *Record mouse cursor*), one term is used per feature (redact, backdrop, scrolling capture, settings file, save folder, *Show in Finder*), and English follows macOS style (curly quotes and apostrophes, title case in menus).

### Fixed
- **The capture toolbar stays put** when *More*, the size row, the beautify bar, or a tool’s options open: they open away from the selection (further down under it, further up over it or inside a full-screen selection) instead of moving the whole toolbar to the other side of the selection. Dragging the toolbar moves its main row; the rows follow on whichever side fits.
- **Copy only copies** in *Capture with Frame*: Enter and the Copy button put the framed capture on the clipboard and show the thumbnail, as in any capture. Before, they followed *Send framed images to*, which by default also saved a file. That setting, now *Framed clipboard images go to*, is for *Frame Clipboard Image* only.
- *Settings → General → Permissions* has *Allowed? Reopen myShot* while Screen Recording is not allowed, as the welcome window does, instead of asking to quit and reopen by hand.
- **Window captures follow the window’s own corners**: what was behind a rounded corner (the desktop, another window) is left out, whatever radius the system gives that window. On macOS 13, or when a window’s outline can’t be read, window captures get the usual 10 pt corner (or the radius set in *Rounded corners*). ⇧-click multi-window captures do the same, and the shadow follows the corners.
- **Several displays**: with a selection on one display, moving the pointer to another no longer takes its keys (a tool key such as R was read there as a color pick and ended the capture), and a click on the other display no longer throws away the annotations.
- Text being typed in the capture overlay or the re-edit window keeps the keyboard when the pointer leaves and comes back.
- The toolbar's Delete, Undo, and Redo while editing a text annotation no longer write the text over another annotation.
- After an undo, the next color change or arrow-key nudge gets its own undo step instead of merging with an older one.
- Auto-Redact works again after Save As is cancelled.
- In the capture overlay, ⌘ combinations other than ⌘C, ⌘S, ⌘⇧S, and ⌘Z no longer switch tools or copy a color; Space saves a ⇧-click multi-window selection.
- **Recording a hotkey in Settings** reads only the Settings window and stops when Settings hides or another app comes forward. Before, *Try* could leave keys pressed in the capture overlay recorded as the hotkey (⌘C, for example).
- Device frames no longer crash on very small images (a 16 px icon) or very tall ones (a long scrolling capture).
- Auto-Redact leaves words such as “risk-assessment” alone, and finds passwords with symbols (`password: P@ssw0rd!`) and after Chinese labels (`密码：`).
- Saved captures record their resolution (144 dpi on Retina, as macOS screenshots do), so Preview, Keynote, Pages, and Word open them at their on-screen size.
- **Recordings that end on a still screen** keep their full length. Before, a video without audio ended at the last change on screen, and a GIF showed its last frame only briefly.
- A second Enter while recording starts after the countdown no longer starts the recorder twice; turning the camera off and on while it starts no longer leaves a camera running.
- A recording whose file can no longer be written (a full disk, say) stops at once with the reason, instead of counting on.
- A Retina capture pinned again from history on a 1× display opens at the size it was taken.
- Undoing a history delete puts the entries back in date order, even after new captures.
- The *Frame Clipboard Image* Shortcuts action shows its Chinese description again.
- Traditional Chinese uses Taiwan terms in more places (縮圖, 浮水印, 登入項目, 輔助使用, 捷徑, 解析度, 垃圾桶, 磁碟, 金鑰, 隱私權與安全性, and others).
- Pin and thumbnail file names use ASCII digits in every region.
- File names from long Chinese templates save: names are kept within the system’s 255-byte limit.
- At launch, history removes images no entry lists any more (left by a force-quit while a delete could still be undone), un-redacted originals included.
- Starting a capture cancels a delayed capture still counting down, which used to close the new capture when it reached 0.
- An update found during a capture or recording is shown when it ends, instead of a day later.
- *Open at login* in the welcome window stays on and says where to allow myShot when Login Items needs approval.
- Saving a note on a history entry always keeps it.

## [1.0.4] - 2026-12-17

### Added
- **Save As** (`⌘⇧S`, or *Save As…* under *More* in the capture toolbar): choose the folder, name, and format for one capture. The name follows the file name template; cancelling goes back to the capture with its annotations.
- **Selection size**: click the size shown above the selection (or *Size* under *More*) for a row of ratios (1:1, 4:3, 3:2, 16:9, 9:16), common sizes (1280×720, 1920×1080, 1080×1080), and *Enter Size…* for an exact width and height in pixels. The selection keeps its center and stays on the screen.
- **Trim recordings**: the thumbnail after an MP4 or MOV recording has a *Trim* button that opens the system trimming controls. The trimmed video replaces the file and the original goes to the Trash.
- **Beautify preview**: the top of *Settings → Beautify* shows a sample window as a window capture and in the chosen frame and backdrop, with the corners, shadow, and watermark, updated as the settings change.
- **All permissions in Settings → General**: Accessibility, Microphone, and Camera are listed next to Screen Recording with what each is for, whether it is allowed, and a button to allow it. The status updates on its own when you come back from System Settings, so the Refresh button is gone.
- **Search in Settings**: type in the sidebar to list only the pages that hold a setting, in English or Chinese whatever the interface language (for example “watermark”, “倒计时”, “dim”).
- **Settings file**: *Settings → Advanced → Configuration* shows `config.json` in Finder, and exports or imports the settings for another Mac. An import keeps this Mac’s save folder when the imported one does not exist here, and a file that is not a myShot settings file is refused.
- **Capture screen options** in *Settings → Capture*: how dark the area outside the selection is, leaving desktop icons out of captures (the wallpaper shows instead), and the system screenshot sound when a capture is copied, saved, or pinned. All off or unchanged by default.
- **Hide the menu bar icon** in *Settings → General*. Hotkeys keep working, the icon comes back while recording, and opening myShot again from Finder or Spotlight shows Settings.
- **History grouped by date** under Today, Yesterday, Previous 7 Days, Previous 30 Days, and then by month; ↑ and ↓ move by row across the headings. **Export** (`⌘E`) copies the selected captures into a folder, named by when they were taken, and shows them in Finder.
- **Capture Full Screen**: opens the capture overlay with the whole display under the pointer selected, ready to annotate or finish with Enter, Space, or T. In the menu bar menu, as `myshot://capture-fullscreen`, and as a hotkey in *Settings → Hotkeys* (unset by default).
- **Keyboard shortcut sheet**: press `?` in the capture overlay to see every key; Esc or a click closes it. The first-capture hint mentions it.
- **Annotation defaults** in *Settings → Annotate*: color (the palette or any other color), stroke width, text size, and mosaic or frosted-glass blur with its strength. *Remember the last style* (on by default) starts each capture with the style used last, now also after a relaunch; changing a default starts from the new defaults.
- **Recording settings** in *Settings → Recording*: video quality (High, Standard, Small file), full Retina or 1× resolution, GIF maximum width, the countdown before recording (none, 3, or 5 seconds; it was always 3), whether the pointer is recorded (it used to follow the screenshot setting), and a separate folder for recordings.
- **Thumbnail settings** in *Settings → Output*: turn the floating thumbnail off (a one-line confirmation shows instead), put it in any corner, and choose how long it stays.
- **JPEG and WebP quality** slider in *Settings → Output*, and a custom color for the watermark (*Settings → Beautify*).
- **Reopen Closed Pin** in the menu bar menu brings back the pin closed last, where it was, with its annotations drawn in. Double-click to close a pin can be turned off in *Settings → Pin*, whose list of controls now covers annotate, compare, grid, nudging, ⌥-drag, copy, and save. The first two pins show a one-line hint of their controls.
- **Loupe**: a swatch of the color under the pointer, a pixel grid when zoomed in enough, the sampled pixel outlined, and larger text.
- **Welcome window on first launch**: shows where myShot lives (the menu bar), walks through the Screen Recording permission with a button that reopens myShot once it is allowed (macOS applies it only to a new process), lists the main hotkeys, and offers *Open at login*. It also opens when a capture is started without the permission, instead of a message asking to relaunch by hand. Existing installs do not see it.
- **Beautify bar in the capture overlay**: with *Beautify* on, pick the device frame and backdrop right under the toolbar. The choice is remembered for the next capture, as in Settings.
- **Custom annotation color**: a color-wheel button next to the palette opens the system color panel above the capture.
- **Rounded rectangles**: a *Rounded* option for the rectangle tool, also when re-editing.
- **Selection hint and loupe while resizing**: the first captures show one line of what can be done before a selection exists, and the loupe stays up while an edge or corner is dragged, for pixel-exact edges.
- **Pins: select and step-number tools, the full palette, and more in the right-click menu**: select an annotation to move it or delete it (⌫), place numbered steps, use the editor's ten colors, and choose *Recognize Text*, *Open in Editor…*, or *Close All Pins*.
- **Thumbnail after a recording**, with its first frame: click to play it, drag the file into another app, or show it in Finder.
- **Recognized text in history**: text read with OCR from a capture keeps the image in history, with the text as its note, so a search finds it. History also gets a thumbnail size slider.
- **Hotkeys for Scrolling Capture and Frame Clipboard Image**, set in *Settings → Hotkeys*. They start unset, and any hotkey can now be cleared with ⌫ while recording it.
- **Recent Captures** in the menu bar menu: the last six history entries with thumbnails; click one to copy it, ⌥-click to pin it.
- **OCR window**: choose the language to read (Chinese + English, English, Japanese, Korean, or automatic; remembered), show the image beside the text to check it, and *Copy and Close* (⌘↩).
- **Floating thumbnail after copying or saving a capture** (including scrolling captures), in the bottom-right corner: drag it into another app, click it to edit the capture again, pin it, or show it in Finder (or save it, when it was only copied). It stays while the pointer is over it, is never part of a later capture, and follows *Show a confirmation when done*.
- **Traditional Chinese (繁體中文)** interface language, chosen automatically for `zh-Hant`, `zh-TW`, `zh-HK`, and `zh-MO` systems, plus Traditional Chinese permission prompts and `README.zh-TW.md`.
- **Privacy section** in *Settings → General* summarizing what stays on the Mac, with buttons to manage history and open the data folder.
- Recording bar now shows when the microphone, system audio, or camera is in use.
- **Confirmation HUD** after copy, save, color pick, QR copy, history copy, and scrolling capture, plus visible errors when saving fails, the clipboard holds no image, or Screen Recording permission is missing. Confirmations can be turned off in *Settings → Output* (“Show a confirmation when done”); errors always show.
- **Editable hotkeys** in *Settings → Hotkeys*: click a hotkey and press a new combination (letters and digits need ⌘, ⌥, or ⌃; F1–F12 also work on their own). Changes apply at once without relaunching, duplicates and combinations taken by macOS or another app are flagged, and *Restore Default Hotkeys* resets them.
- **Open at login** toggle in *Settings → General*, using the system's Login Items.
- **Capture overlay keyboard and modifier controls**: arrow keys move the selected annotation, or the selection, by 1 px (10 px with ⇧); ⌥ + arrow resizes the selection; ⇧ while dragging makes squares and circles and snaps arrows to 45°; ⌘C copies like Enter.
- Raycast script commands for *Capture Last Area*, *Delayed Capture* (with an optional number of seconds), and *Frame Clipboard Image*, and a *Frame Clipboard Image* action in the Shortcuts app (with Simplified and Traditional Chinese names).
- **Notes on history entries**: right-click an entry and choose *Add Note…*; the note shows on the card and is found by search. The right-click menu also has Copy, Edit, Pin Again, Reveal in Finder / Save to File, and Delete.
- `myshot://preferences?tab=…` opens Settings on that page (`hotkeys`, `capture`, `output`, `record`, `beautify`, `annotation`, `pin`, `general`, `advanced`, `about`, or aliases such as `watermark`, `privacy`, and `automation`); the parameter used to be ignored.
- **Black and gray** in the annotation palette (now 2 × 5), with color names as tooltips and for VoiceOver. Pins get black too.
- The annotation color and sizes you last used carry over to the next capture in the same session.
- **Recording in the menu bar**: while recording, the menu bar icon turns into a red dot with the elapsed time, and the menu item reads *Stop Recording*.
- *Close All Pins* in the menu bar menu while pins are open; *Save As…* in the pin's right-click menu.
- **History window keyboard and Finder-style controls**: Space opens Quick Look, double-click or Return edits again, click / ⌘-click / ⇧-click / arrow keys / ⌘A select, ⌫ deletes the selection and ⌘Z (or the Undo banner) brings it back for a few seconds. Thumbnails can be dragged into other apps.
- **⌥-drag a pin** to drop its image (with annotations) into Finder, Mail, a chat, and so on.
- *Scrolling Capture* and *Frame Clipboard Image* in the menu bar menu.
- *Show in Finder after saving* option, applied to every kind of save.
- Annotation tool buttons show their shortcut letter in the corner.
- Hidden main menu so ⌘C / ⌘V / ⌘X / ⌘A / ⌘Z work in text fields (OCR result, annotation text, Settings, history search) and ⌘W closes windows. It has no Quit item, so ⌘Q cannot end a capture or recording by accident.

- **VoiceOver names for icon-only buttons** in the recording bar, pin toolbar, scrolling capture bar, history window, QR code navigation, and Settings. On/off buttons (system audio, microphone, camera, highlights, cursor, annotate) also announce their state, and the selected pin tool, stroke width, and color are announced as selected.
- Simplified and Traditional Chinese names, descriptions, and Siri phrases for myShot's Shortcuts actions (`Localizable.strings` and `AppShortcuts.strings` in each `.lproj`).
- CI marks every compiler warning on its line and lists them in the job summary (`scripts/check-warnings.sh`); adding `.github/warning-budget` makes it fail when warnings go above that number.

### Changed
- **Settings sidebar order**: General first, then Hotkeys, Capture, Annotate, Output, Beautify, Pin, Recording, Advanced, and About. The page header is one line, leaving more room for the settings.
- **Fixed keys in one place**: the keys for before selecting (color picker, multi-window), after selecting, and pins moved to *Settings → Hotkeys*, instead of being repeated on the Capture, Annotate, and Pin pages.
- **History settings moved to Output**, with the space history takes on disk and a *Manage…* button. *Capture mouse cursor* moved next to the other capture screen options.
- **One “When done, show” choice** (a thumbnail, a one-line confirmation, or nothing) replaces two switches, so turning confirmations off no longer hides the thumbnail settings without a word.
- Settings that the chosen format cannot use stay visible but disabled, with the reason (image quality for PNG, video quality for GIF, GIF width for video); settings that depend on a switch are hidden while it is off.
- Messages under the capture toolbar look different for confirmations (green check), problems (orange warning, shown longer), and notes.
- The pin’s right-click menu shows its keys on the right, as macOS menus do, instead of in the item names; *Reset to 100%* is now *Actual Size*. Click-through is called the same in both states.
- Hiding the menu bar icon asks first and says how to get back to Settings.
- **Settings regrouped.** A new *Advanced* page holds automation (URL scheme, Shortcuts, Raycast) and the settings file (show, import, export, restore defaults), so *General* keeps privacy, startup, language, permissions, and updates. *Output* now has *Saving* and *When Done* (copy, Finder, confirmation, thumbnail) sections, and the watermark moved to *Beautify*, which uses the same grouped layout as the other pages instead of its own cards and bottom bar. The bottom bar of the window only shows while Screen Recording is not allowed or to confirm something just done. *About* links to the source code, release notes, and issue reports instead of repeating the privacy summary. `myshot://preferences?tab=watermark` now opens *Beautify*.
- **Preferences is now called Settings** everywhere (menus, window title, README), as in macOS 13 and later.
- **Quick Start is no longer a Settings page**; its content was the welcome window’s. Settings opens on *General* the first time, where *Show…* brings the welcome window back, which now also mentions the `?` key sheet. `myshot://preferences?tab=start` opens *General*.
- **A QR code or barcode in the selection shows as a small badge** under the toolbar instead of the full bar; click it for the content, Copy, and Open.
- Removed the unused `preset_width` and `preset_height` settings.
- Settings reopens on the page last looked at, and its footer shows whether Screen Recording is allowed (with a button to allow it) instead of the last status message; confirmations of what was done there show briefly.
- History cards show dates as *Today 14:03*, *Yesterday*, or *Mar 2*, with the year only for earlier years, and placeholder sources (scrolling captures, the desktop) as words in the interface language.
- The capture toolbar's cancel (×) button moved to the left end, away from Copy and Save; *Quick* is now *Presets*, and the mosaic panel no longer repeats the *Smart Redact* button.
- The capture toolbar no longer covers a full-screen selection from the top of the screen (and under the menu bar or camera notch): when there is no room below or above the selection, it sits inside the selection's bottom edge.
- Overlay messages use a neutral info icon instead of the auto-redact wand.
- Shorter, consistent names across the menu bar, Settings, status messages, history, OCR window, and automation. Recording settings moved to their own Settings page, and capture modes are shown as an *Action | Hotkey | Options* table.
- Menu items and hotkey hints follow the configured hotkeys instead of a hardcoded `⌥A`.
- Permission prompts now say where captures, audio, and video go, and are localized in English, Simplified Chinese, and Traditional Chinese.
- README rewritten: install first, shorter feature list, privacy details, and links to all three languages.
- **Pins open where you captured them** instead of in the middle of the screen (pins from the clipboard or history still open centered), and wheel zoom keeps the point under the cursor in place.
- Saving a pin (⌘S) uses the configured folder, format, and file name instead of a PNG-only save dialog; copying or saving a pin is confirmed on screen.
- The scroll wheel uses the same size ranges as the toolbar sliders, changes the selected annotation in Select mode, and on a trackpad moves one step per 12 points instead of one per event.
- OCR window: Return inserts a line break while editing; *Copy All* moved to ⌘↩. Closing the window from the title bar now ends the OCR session properly.
- Menu bar menu: capture actions come first; Settings, Check for Updates, and Quit are at the bottom.
- In Settings, History lives only in its own window (Settings links to it), and the color picker keys moved into *Capture*.
- **Settings pages split by task.** The long *Capture* page is now three: *Hotkeys* (the global hotkeys), *Capture* (selection, color picker, and history), and *Output* (save location, format, file name, what happens after saving, and watermark). Rounded corners and the shadow moved to *Beautify* (formerly *Frames*), next to device frames and backdrops. `myshot://preferences?tab=` accepts `hotkeys`, `output`, and aliases such as `watermark` and `save`.
- **The drop shadow is only added to window captures**, as in macOS. An area capture keeps the exact size of the selection instead of gaining a transparent margin; windows picked by clicking them, *Capture Window Under Cursor*, and multi-window captures still get the shadow (*Settings → Beautify → Shadow on window captures*).
- **Narrower capture toolbar.** Scrolling capture, recording, text recognition, and auto-redact moved behind a *More* (⋯) button, which opens a row with their names and keys; S, W, O, and I work as before. The toolbar is three buttons shorter and fits better over small selections and laptop screens.
- Tool names in the capture and pin toolbars match Settings and the README (*Pen*, *Text*, *Step Number*, *Pin*, *Compare*), and the opacity readouts show “%”.
- Saving a recording or a framed capture no longer opens Finder every time; like every other save it shows a confirmation, and Finder only if *Show in Finder after saving* is on.
- **Esc steps back one layer** in the capture overlay: it first deselects the selected annotation, then returns to the Select tool, and only then cancels the capture.

### Fixed
- Failed settings exports and imports were confirmed with a green check mark in the Settings footer; they now show a warning and stay longer.
- The device frame cards in *Settings → Beautify* were bright white in dark mode.
- Pressing **S** or **W** (or their toolbar buttons) on a selection smaller than 20 × 20, or with several windows selected, now says why scrolling capture or recording cannot start instead of doing nothing.
- If the capture image cannot be produced, the overlay stays open with a message and keeps the annotations, instead of closing as if cancelled.
- **Fixed a possible crash in text recognition, auto-redaction, and QR code detection.** When Apple Vision failed on an image, myShot could resume the same task twice and quit. QR code detection runs on every selection, so any Vision error could end the capture.
- *Merge Lines* in the OCR window joins Chinese and Japanese lines without inserting spaces, rejoins English words hyphenated across lines, and keeps your edits: edits made before merging come back with *Restore Lines*, and editing the merged text keeps it.
- Scrolling capture no longer rebuilds the full-size image about seven times a second just for the preview, which used hundreds of MB on long pages; the preview is drawn from a small copy. When the image reaches its maximum length, the bar says so and Auto-Scroll stops, instead of scrolling on with nothing added.
- Searching history no longer creates a date formatter for every entry on each keystroke, which made typing lag with a long history.
- Exported images keep the display's color space (for example Display P3) that the capture was taken in, instead of being converted to a generic device RGB on every export, annotation, frame, watermark, and scrolling capture. Saturated colors no longer shift or clip.
- *Edit* on a history entry keeps the image's full resolution. A capture larger than the editing window used to come back downscaled, and small or very long captures were stretched out of shape and shifted away from their annotations.
- If the display a recording area was chosen on is disconnected before recording starts, myShot says so instead of recording the same area of another display. Recording file names always use ASCII digits, whatever the region setting.
- The *Delayed Screenshot* Shortcuts action keeps its delay between 1 and 60 seconds, like `myshot://delayed`, instead of accepting any number.
- *Pin from Clipboard* and *Frame Clipboard Image* use the image file when one was copied in Finder, instead of the file icon Finder also puts on the clipboard.
- **A save that fails no longer loses the capture.** If a capture, scrolling capture, or framed capture cannot be written (removed drive, folder without write access), it is copied to the clipboard and kept in history, and the message names the folder that failed. Saving a pin names the folder too, and *Save As…* on a pin warns when the file could not be written.
- History actions (copy, pin again, edit again, export) on a capture whose image file was deleted outside myShot now say so instead of doing nothing, and a failed export is reported.
- *Open Save Folder* creates the folder if it was deleted, and reports when it cannot be opened.
- Capturing the window under the cursor reports a failure instead of ending silently when the image cannot be produced.
- The last compiler warnings (camera picture-in-picture and the recording timer) are fixed, and CI now fails on any new warning (`.github/warning-budget` is 0).
- The website lists Traditional Chinese among the interface languages.
- **Interrupted recordings are saved and explained.** When macOS ends a recording on its own (stopped from the screen-sharing indicator in the menu bar, the recorded display is unplugged or sleeps, or Screen Recording permission is revoked), myShot now saves what was recorded and shows why, instead of leaving the recording bar and menu bar timer counting on an empty stream. A recording that stops but cannot be written now reports a failure instead of “Recording cancelled”.
- The history window no longer stalls while scrolling: thumbnails are decoded in the background, a few at a time, instead of on the main thread as each card appears.
- History problems are no longer silent: if a capture cannot be added or the history index cannot be saved (full disk, folder permissions), an error is shown once. A damaged history index is kept as `history.damaged-<date>.json` instead of being overwritten by the next capture.
- Settings are no longer reset without a word: a damaged `config.json` is kept as `config.damaged-<date>.json` and an error says so, instead of being replaced by defaults on the next change. An error is also shown once if settings cannot be saved.
- Unplugging, resizing, or rearranging a display during a capture no longer leaves the capture overlay on the wrong screen or at the wrong size. Screens without a selection are closed and the capture continues; if the changed screen held the selection, the capture, scrolling capture, or recording setup is cancelled with a message asking to start again. A recording in progress keeps going.
- Taking a screenshot while recording no longer stops the recording (and no longer leaves its file behind while reporting it as cancelled). Starting a second recording from the overlay while one is running is refused with a message.
- The magnifier's window title is shortened to fit with an ellipsis instead of being cut at 13 characters.
- Very thin images are no longer stretched to an 80 pt minimum when pinned, which also misaligned pin annotations.
- The recording timer follows the real elapsed time and pauses accurately instead of counting timer ticks.
- Cancelling a recording deletes the partly written file, including when the cancel lands while the recorder is still starting.
- Clicking outside the selection while it has annotations no longer starts a new selection that silently discards every annotation; a hint explains how to select again (undo the annotations first).
- The update-check description no longer claims there is no network access while it is off; a manual check also contacts GitHub.
- Website and README no longer claim "zero network requests".

## [1.0.3] - 2026-12-16

### Fixed
- **Rate-Limit Resilient In-App Update Checks**:
  - Automatically falls back to the rate-limit-free `github.com/xmllein/myShot/releases/latest` `HEAD` redirect when unauthenticated GitHub REST API requests hit HTTP `403` / `429` (common on shared proxy/VPN egress IPs), and surfaces a clearer rate-limit message if both endpoints fail.

## [1.0.2] - 2026-12-16

### Fixed
- **Privacy-Safe Redacted History Storage**:
  - Captures containing manual or Smart Auto-Redaction mosaic annotations are now stored flattened without retaining unredacted `_raw.png` originals or editable mosaic overlays; legacy redacted entries are automatically migrated on load.
- **Accurate Image Format Export**:
  - Runtime ImageIO capability detection ensures WebP is only offered and written when truly encodable (otherwise falls back to real `.png` with matching extension and filename preview).
  - JPEG exports now composite onto a white background so transparent corners, shadows, and transparent beautify backdrops no longer render black.
- **GIF Recording Memory & Timing**:
  - Added a 1 GiB decoded-frame memory budget (`GIFFrameScheduler`) with an 80% warning and automatic stop-and-save at the limit.
  - Frame delays now follow real presentation timestamps (skipping idle frames and merging sub-20ms intervals) so pauses and static stretches preserve true duration.
- **Graceful Single-Instance Handoff**:
  - Launching a new instance sends a distributed quit request and waits gracefully instead of force-killing an active instance, allowing in-progress recordings to finish and save cleanly before reloading config and history.
- **Release Workflow & Update Checks**:
  - Fixed `.github/workflows/release.yml` invalid step-level `secrets` condition via a job-level `HAS_DEVELOPER_ID_CERT` flag, and removed hardcoded version fallbacks in `UpdateCheckerService` and release scripts.
  - Re-evaluated automatic update checks hourly for long-running sessions without interrupting active captures, and added on-screen confirmation for URL-triggered window captures.

### Improved
- **Main-Thread Responsiveness**: moved history PNG encoding/disk I/O, debounced config writes, and manual image exports (`ClipboardService.saveImageInBackground`) onto background queues with cached per-entry disk usage.
- **Smart Auto-Redaction Card Detection**: expanded bank card detection to cover grouped 16–19 digit and 4-6-5 formats as well as contiguous 15–19 digit Luhn-valid numbers.

## [1.0.1] - 2026-12-16

### Fixed
- **Streamlined Screen Recording Permission Flow**:
  - Stopped auto-opening the Preferences window when Screen Recording permission is missing, letting the native macOS system permission dialog handle authorization directly without redundant popups.
  - Removed the "First-Time Setup: Enable Screen Recording" onboarding card from Quick Start and the top permission banner across Preferences tabs (permission status and System Settings shortcut remain available in Preferences → General and the menu bar).

## [1.0.0] - 2026-12-16

### Added
- **Apple Developer ID Code Signing & Notarization**:
  - Added Hardened Runtime entitlements (`assets/macos/myShot.entitlements`) for microphone and camera access.
  - Upgraded `scripts/release.sh` and `.github/workflows/release.yml` with full `codesign --options runtime --timestamp`, `xcrun notarytool submit --wait`, `xcrun stapler staple`, and `spctl --assess` Gatekeeper verification for both `.app` ZIP and `.dmg` installers (zero Gatekeeper warnings on first launch).
- **Opt-In In-App Update Checker**:
  - Added `UpdateCheckerService` backed by GitHub Releases API (`xmllein/myShot/releases/latest`) with semantic version comparison, automatic `arm64` / `universal` DMG asset matching, and "Skip This Version" support.
  - Strictly opt-in (`check_updates_automatically` defaults to `false` — zero background network requests unless explicitly enabled or manually triggered from Menu Bar / Preferences).
- **Automation & Ecosystem Integration**:
  - **URL Scheme (`myshot://`)**: registered `CFBundleURLTypes` and added `AutomationRouter` supporting `capture`, `capture-last`, `capture-window`, `ocr`, `record`, `pin`, `delayed?seconds=N`, `beautify`, `history`, `preferences`, `open-save-dir`, and `check-updates`.
  - **macOS Shortcuts (`AppIntents`)**: added native `AppIntent` actions and `AppShortcutsProvider` (`MyShotAppShortcuts`) for macOS Shortcuts and Spotlight.
  - **Raycast Script Commands**: added ready-to-use scripts under `integrations/raycast/` plus one-click copyable `myshot://` endpoints in Preferences → General.

## [0.3.1] - 2026-12-15

### Fixed
- **Double-Click Inside Selection Across All Tools**: double-clicking inside the capture selection now triggers the configured action (Copy / Pin / Save) regardless of the active annotation tool (Arrow, Rectangle, Ellipse, Freehand, Mosaic, Highlight, Text, or Counter), while preserving double-click inline editing on existing text annotations and rolling back accidental first-click counter dots or empty inline text fields.

## [0.3.0] - 2026-12-15

### Added
- **Advanced Screen Recording**:
  - Real-time **Microphone + System Audio dual-track PCM mixing** (`DualAudioMixer`) with soft-clipping for MP4/MOV recordings.
  - **Camera Picture-in-Picture (PiP)** floating webcam overlay (draggable, scroll-to-resize, double-click/right-click to toggle circle or rounded rectangle) captured directly into recordings via `SCContentFilter` window exceptions.
  - **Keystroke & Mouse Click Highlights**: live expanding click ripple rings and bottom-center keycap HUD captured during screen recording.
- **Instant Local QR / Barcode Recognition**: automatic offline Apple Vision `VNDetectBarcodesRequest` inside the capture overlay with green corner bracket highlights, one-click Copy Payload, and one-click Open Link for URLs.
- **Local Smart Auto-Redaction (`I`)**: one-click offline Vision OCR + pattern engine (`SmartRedactService`) that automatically detects and blurs emails, phone numbers, API tokens (OpenAI/GitHub/AWS/JWT/Bearer), secret credentials, ID numbers, and bank cards using editable, undoable vector mosaic annotations.
- **Pin Direct Annotation & Translucent UI Compare Mode**:
  - Direct vector annotation (`A`) on floating pin windows (Rectangle, Ellipse, Arrow, Freehand, Mosaic, Highlight, Text) with Undo/Redo and Retina composited copy.
  - Semi-transparent **UI Pixel Comparison Mode (`C`)** with quick opacity presets (30%/50%/70%), toggleable 16px alignment grid & pixel coordinate crosshair (`G`), 1px/10px arrow-key nudging, and Mouse Click-Through mode.

## [0.2.0] - 2026-12-15

### Added
- **Local Screenshot History Gallery** (`⌥ H`, Menu Bar, and Preferences tab): offline local archive with instant search (app, dimensions, date, note), category filters, quick copy, re-pin, one-click cleanup with disk usage display, and a manual Enable/Disable switch.
- **Lossless Re-Editing**: re-open any archived screenshot in the interactive editor with original un-annotated pixels and fully editable vector annotations restored.
- **Full Selectable & Editable Vector Annotations** (`V` / `Delete`): click any drawn shape (rectangle, ellipse, arrow, freehand, mosaic/frosted glass, highlight, text, step counter) to drag-move, resize via 8 control handles, restyle live in the contextual sub-panel, or double-click text to edit inline.
- **Custom Export Filename Templates**: configurable filename templates with `{date}`, `{time}`, `{datetime}`, `{timestamp}`, `{width}`, `{height}`, `{app}`, and `{format}` tokens, live preview, preset picker, and collision-safe numbering.
- **Local Watermark Presets**: optional on-device CoreGraphics text watermarks (4 corners, center, diagonal tiled) with font size, opacity, angle, color, built-in & custom presets (automatically bypassed during OCR).
- **Homebrew Cask Distribution**: added `Casks/myshot.rb` (`arm64` + `universal`), `scripts/update-homebrew-cask.sh`, and automated Cask generation in `.github/workflows/release.yml`.
- **Configurable Double-Click Action & App Brand Icon**: customize double-click inside capture selection (Copy / Pin / Save / Disabled) and updated native macOS brand icon.
- Automated CI workflow (`swift build` and `swift test` on macOS) and expanded unit test suite (`MyShotAppTests`).

### Improved
- Directional resize cursors (`↕`, `↔`, `⤡`, `⤢`) and hover-highlighted control handles on both capture selections and vector annotations.
- Open-source governance and community documentation (`CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, issue forms, and PR template).

## [0.1.0] - 2026-12-15

### Added
- Multi-monitor Retina capture powered by `ScreenCaptureKit` with auto window snapping, `⇧+Click` multi-window composition, last-area replay, cursor-window capture, and delayed countdown HUD.
- Vector annotation suite (Rectangle, Ellipse, Arrow, Freehand, GPU `CoreImage` Mosaic, Highlight, CJK IME Text, Step Counters) with Undo/Redo and live scroll-wheel sizing.
- Beautify & Device Frame export with 10 high-DPI vector hardware mockups and curated gradient or transparent backdrops.
- Floating borderless `NSPanel` pin windows across macOS Spaces and full-screen apps with zoom and opacity controls.
- Vertical scrolling long capture with coarse-to-fine grayscale stitching and optional Auto-Scroll.
- Area screen recording (`MP4` / `MOV` / `GIF`, 15/30/60 fps, system audio, cursor toggle).
- Offline Apple Vision OCR (Chinese & English) with editable result window and reversible line-merging.
- Pixel loupe and color picker (`#HEX`, raw `HEX`, `rgb(...)`).
- Bilingual native UI (`Follow System` / `English` / `简体中文`) and automated GitHub Releases (`arm64` + `universal`).
