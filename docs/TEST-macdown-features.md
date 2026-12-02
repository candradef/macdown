# MyForms / MacDown — feature test backlog

Agent and Carlos use this like the HOA Portal zips backlog.

**How to run**
- Unit tests: `./Tools/run-tests.sh` (must stay green).
- Manual / agent UI: build & run MacDown in Xcode (⌘R), then work the steps below.
- Fixtures: `Tools/test-fixtures/`.
- Report: one end table — **Step | Result | Notes** with Pass / Fail / Needs Carlos / N/A.

**Setup**
1. Open `MacDown.xcworkspace` (not the `.xcodeproj`).
2. Scheme **MacDown**, destination **My Mac**.
3. Prefer a fresh untitled doc or open a fixture from `Tools/test-fixtures/`.

**Two different UIs (don’t mix them up)**
- **`.md` file** (classic MacDown): left = editable markdown, right = **read-only** preview. Toolbar edits the left pane.
- **Word-like forms**: **File → New Form** or **File → New from Template…** (`.myforms` canvas). That is where you click the page and type like Office — not the markdown preview pane.

---

## 0.1.0 — Baseline: build, unit tests, open app

1. `./Tools/run-tests.sh` → all MacDownTests pass.
2. Build & run MacDown from Xcode → app launches with an editor window.
3. Quit with ⌘Q → clean exit, no crash dialog.

Pass: unit tests green; app launches and quits cleanly.

---

## 0.1.1 — Open and view markdown

1. File → Open → `Tools/test-fixtures/sample-markdown.md`.
2. Preview pane shows rendered heading, bold/italic, list, table, code block.
3. Edit the title in the editor → preview updates (live or after a short pause).
4. File → Open → `Tools/test-fixtures/llc-form-placeholder.md` → table and blanks render.

Pass: both fixtures open; preview matches markdown content.

---

## 0.1.2 — Layout / panes

1. View (or toolbar Layout) → toggle **preview** off → editor only.
2. Toggle preview back on → split returns.
3. Set editor one-quarter / equal / three-quarters → split ratio changes and sticks for the window.
4. Toggle toolbar off/on → toolbar hides and returns.

Pass: panes and toolbar behave without blanking the document.

---

## 0.1.3 — Formatting commands

In an untitled doc, type `hello` then select it and use Format / shortcuts:

1. Strong → `**hello**` (or equivalent) and preview shows bold.
2. Emphasis → italic in preview.
3. Inline code → monospaced in preview.
4. Convert selection / line to H1–H3 → heading levels render.
5. Toggle unordered list and ordered list → list markers appear and preview lists.
6. Toggle blockquote → `>` prefix and preview quote.

Pass: each command changes markdown and preview as expected.

---

## 0.1.4 — Export and print

Using `sample-markdown.md`:

1. File → Export → HTML → save to Desktop/tmp → open in browser; headings/lists present.
2. File → Export → PDF → file opens; content readable.
3. File → Print… → print dialog opens against the **preview** (cancel is fine).
4. Copy HTML (if menu present) → paste into a text editor → HTML fragment present.

Pass: export files created; print dialog appears without crash.

---

## 0.1.5 — Preferences smoke

1. MacDown → Preferences → General: change a harmless option (e.g. word count) → window reflects it.
2. Editor: switch theme → editor colors change.
3. Rendering / HTML: switch stylesheet → preview styling changes.
4. Close Preferences → reopen → last choices still selected.

Pass: prefs apply and persist for the session (and after relaunch if tested).

---

## 0.1.6 — New / save / reopen

1. File → New → type markdown → Save As under `/tmp/myforms-smoke.md`.
2. Close the tab/window → Open that file again → content restored.
3. Dirty document: edit, try close → save prompt (Save / Don’t Save / Cancel) works.

Pass: round-trip save/open; dirty prompt behaves.

---

## 0.1.7 — Office-style document tabs

Unit: `./Tools/run-tests.sh` includes `MPDocumentTabbingTests` (identifier + host selection + attach).

1. Launch MacDown (one editor window/tab).
2. File → Open → `Tools/test-fixtures/sample-markdown.md` → opens as a **tab** in the same window (not a second floating window), even if macOS “Prefer tabs when opening documents” is Never.
3. File → New → another tab appears in the same tab bar; switch between tabs — each keeps its own content.
4. File → Open → `Tools/test-fixtures/llc-form-placeholder.md` → third tab in the same window.
5. ⌘W on a middle tab → that document closes; other tabs stay; app does not quit.
6. Optional: drag a tab out → separate window; File → New again → new doc tabs with the focused window’s group (or rejoins after dragging the tab back).

Pass: multiple documents share one window via tabs; closing a tab does not quit the app while others remain; unit tests green.

---

## 0.2.0 — Design a form (Publisher canvas)

Unit: `MFDocumentModelTests` (serialize, fields, HTML, markdown, sample fixture).

1. File → **New Form** (or ⌘⇧N) → Design mode page canvas appears with **grid** + margin guides.
2. Toolbar shows SF Symbol icons for **Text** / **Field** / **Shape** / **Image** / markdown / print.
3. Select a text box → use the inspector **color well** (popover stays in the form window) → text color updates.
4. Type in a heading box → box **grows**; or use **Fit box to text**. Drag the **blue corner** to resize manually. **Drag the edge** to move; **click again** (or Return / double-click) to type inside a selected box.
5. Select a box → **Delete** toolbar / **Delete box** / Delete key removes it. **⌘Z** / Edit → Undo restores move, delete, add, color, etc.; **⇧⌘Z** redoes.
6. Long convert: **bottom page bar** shows **Page N of M** with **Prev/Next** and **Add page**.
7. Toolbar **zoom** group (− / slider / + / Fit / window-follow checkbox), trackpad pinch, or **⌘− / ⌘+ / ⌘0**. With window-follow on (default), widening the window zooms the Letter page.
8. Select a field → set key + Required → persists after save/reopen.
8. Save as `/tmp/demo.myforms` → reopen → elements restored.

Pass: design tools work; `.myforms` round-trips; editing/paging/delete usable.

---

## 0.2.1 — Fillable contract workflow

1. File → **New from Template…** → choose `sample-contract.myforms` → opens in **Fill** mode.
2. Leave required fields empty → toolbar **Print** → alert naming the missing field (e.g. Client name); focus moves to that field.
3. Fill `client_name`, `contract_date`, `signature` (type name); toggle checkbox optional.
4. Print → print dialog appears (cancel OK) or Export PDF path works without required-field alert.
5. Save → prompted as filled copy (template not overwritten). Re-open template from New from Template → fields blank again.
6. Toolbar **Markdown** → exported `.md` lists field labels/values.

Pass: fill → required gate → print; template stays blank; markdown export works.

---

## 0.2.2 — Classic markdown still works

1. File → **New Markdown Document** → classic MacDown editor/preview.
2. Type / edit text → **⌘Z** undoes typing; **⇧⌘Z** redoes (Edit menu Undo/Redo).
3. Open `Tools/test-fixtures/sample-markdown.md` → preview OK; tabs still behave (0.1.7).

Pass: markdown path unchanged beside MyForms docs; undo works in the editor.

---

## 0.2.3 — Markdown ↔ Form conversion

Unit: `MFMarkdownImporterTests` (import + round-trip export).

1. Open `Tools/test-fixtures/sample-markdown.md` (classic preview).
2. File → **Convert Markdown to Form…** → editable `.myforms` canvas opens with headings/text boxes (Design mode). With no `.md` frontmost, the same item shows an Open panel to pick a file.
3. Edit a text box on the canvas → toolbar **As Markdown** → classic MacDown window opens with updated content (headings preserved where possible).
4. On a form, toolbar **Save .md** writes a markdown file without replacing the `.myforms`.

Pass: both directions work; original `.md` left unchanged unless you save over it.

---

## Regression reminder

After any non-trivial change, re-run **0.1.0** unit tests and the sections that touch the change (preview, export, print, design, or fill).
