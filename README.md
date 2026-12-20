# Noteinone

A free, open-source PDF reader and note-taking app for iPad, built for Apple Pencil.

Read and mark up PDFs on one side of the screen and take notes on the other. Write by hand, type in Markdown, record lectures, and find anything later with one search box that covers your notes, your PDFs, your handwriting and your recordings. Everything stays on your iPad.

> **Status:** in active development. The first installable build will be published on the [Releases](../../releases) page. Until then, the features below describe what version 1 ships with.

## What you can do with it

**Read**
- Open several documents in tabs, or two side by side.
- Scroll pages continuously, vertically or horizontally, with a page thumbnail sidebar.
- Pinch to zoom around your fingers. Large PDFs (500+ pages) stay smooth.
- Widen the margins around any page to make room for handwritten notes.
- Have a page read aloud, with the current sentence highlighted.

**Mark up PDFs**
- Pen, highlighter and eraser with pressure and tilt. Highlights never cover the text underneath.
- Hold the Pencil still at the end of a stroke to turn it into a straight line.
- Highlight text precisely, even across multi-column layouts.
- Lasso ink, notes and text boxes together to move, resize or recolour them.
- Add sticky notes, callouts and text boxes.
- Fill in PDF forms and sign with a saved signature or a digital certificate.
- Reorder, insert and delete pages, crop a region into your notes, and export with an optional watermark.
- Scanned PDFs are made searchable with on-device text recognition.

**Take notes**
- Markdown notes with headings, lists, checkboxes, tables and code blocks.
- Images, files, links and audio recordings. Notes written during a recording are synced to it: tap your writing to hear that moment again.
- Handwriting is recognised in the background so it can be searched, and can be converted to typed text.
- Link notes with `[[Note name]]` and see which notes link back.

**Study**
- Cover answers with revealer tape and tap to check yourself.
- Built-in focus timer and calculator.
- Notebook covers and page templates: blank, ruled, grid, dot and Cornell.

**Organise and search**
- Folders, nested notebooks, tags and colours.
- One search across typed notes, PDF text, scanned pages, handwriting and audio transcripts.

**Private by design**
- No account, no cloud, no tracking. Your files live in the app's storage on your iPad and are included in your normal iPad backups.

## Requirements

- An iPad running iPadOS 26 or later.
- An Apple Pencil is recommended. Squeeze and barrel roll need an Apple Pencil Pro; double-tap needs an Apple Pencil (2nd generation) or Pro.

## Install on your iPad

Noteinone is distributed as an `.ipa` file that you sideload with AltStore or SideStore, using your own free Apple ID.

### With AltStore (needs a Windows PC or Mac)

1. Install **AltServer** on your computer from [altstore.io](https://altstore.io) and follow its guide to install **AltStore** on your iPad.
2. On your iPad, download `Noteinone.ipa` from this repository's [Releases](../../releases) page.
3. Open AltStore, go to **My Apps**, tap **+**, and choose the downloaded `Noteinone.ipa`.
4. Sign in with your Apple ID when asked. Noteinone appears on your Home Screen.
5. With a free Apple ID, apps must be refreshed every 7 days. Keep AltServer running on your computer on the same Wi-Fi and AltStore refreshes automatically, or tap **Refresh All** in AltStore.

### With SideStore (no computer after setup)

1. Set up SideStore by following [sidestore.io](https://sidestore.io).
2. Download `Noteinone.ipa` from [Releases](../../releases), then in SideStore tap **+** and choose the file.
3. SideStore refreshes the app on the iPad itself every 7 days.

### Build from source (Mac)

Building requires a Mac with Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/amankumarmishra/noteinone.git
cd noteinone
xcodegen generate
open Noteinone.xcodeproj
```

Select your iPad as the run destination and press Run.

## How to use it

### Library
Your documents and notebooks appear as covers. Use the sidebar to filter by folder or tag. Tap **New** to create a notebook (pick a cover and page template), import a PDF from Files, or scan a paper document with the camera.

### Workspace
Opening a PDF shows it next to its note.
- Drag the divider to resize the two sides; double-tap it to hide the note.
- Switch the right side between **Note** and **Document** to compare two PDFs.
- **Layout** sets vertical or horizontal scrolling and turns on wider margins.
- **Read aloud** speaks the current page and highlights each sentence.

### Pencil tools
The tool bar floats beside the page and fades while you write. Drag its handle to dock it on the left, right or top, away from your writing hand.

| Tool | What it does |
|------|--------------|
| Pen | Pressure- and tilt-sensitive ink |
| Highlighter | Transparent ink that keeps text readable |
| Eraser | Erases whole strokes or parts of them |
| Lasso | Selects ink, notes and text boxes to move, resize, recolour, copy or delete |
| Text | Places a text box anywhere on the page |
| Tape | Covers content; tap the tape to reveal what is underneath |

### Gestures

| Input | Action |
|-------|--------|
| Apple Pencil | Draws with the current tool. Fingers scroll and do not draw, unless you turn on **Draw with finger** |
| Hold the Pencil still at the end of a stroke | Straightens the stroke into a line |
| Double-tap the Pencil | Switches to the eraser and back (configurable) |
| Squeeze the Pencil (Pro) | Opens the quick tool wheel where the Pencil is hovering |
| Long-press with a finger | Opens the quick tool wheel |
| Pinch | Zoom |
| Two-finger tap / three-finger tap | Undo / redo |

With a keyboard: ⌘K search, ⌘Z undo, ⇧⌘Z redo, ⌘\ show or hide the note, ⌘1 to ⌘6 choose a tool.

### Study mode
Open a notebook page and switch to **Study**. Tap any tape to reveal the answer under it, or use **Reveal all** and **Hide all**. The progress counter shows how many you have uncovered. The timer in the top bar runs focus sessions (tap to start or pause, press and hold to reset), and the calculator is one tap away.

### Recording
Tap the microphone in a note to record. Anything you write while recording is linked to that moment: play the recording to see your notes light up as it reaches them, or tap a line of writing to jump to it. Recordings are transcribed on the device so their words show up in search.

### Search
Press ⌘K or tap the search field. Results are grouped by where the match was found: notes, PDF text, handwriting, scanned pages and audio. Filter with the chips at the top, and tap a result to jump to the exact page or moment.

### Export
Use the share button to export a PDF with your annotations (still editable in other PDF apps), a flattened PDF, or a note as Markdown. You can add a watermark to exported PDFs.

## Contributing

Issues and pull requests are welcome. Please open an issue to discuss larger changes first.

## License

[MIT](LICENSE)
