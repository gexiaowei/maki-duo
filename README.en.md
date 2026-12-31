<p align="center">
  <img src="assets/logos/app-icon-1024.png" width="128" alt="Maki Duo icon">
</p>

<h1 align="center">Maki Duo</h1>

<p align="center">
  <b>A native macOS dual-pane Markdown editor built for software design docs.</b><br>
  Architecture proposals · API sequences · module topology · design reviews — write it, then ship it.
</p>

<p align="center">
  <a href="https://github.com/gexiaowei/maki-duo/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/gexiaowei/maki-duo?color=0a84ff"></a>
  <img alt="Platform" src="https://img.shields.io/badge/macOS-14%2B-lightgrey">
  <img alt="Architecture" src="https://img.shields.io/badge/macOS-arm64%20%7C%20x86__64-lightgrey">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT-green"></a>
</p>

<p align="center">
  <a href="https://github.com/gexiaowei/maki-duo/releases/latest"><b>⬇️ Download</b></a> ·
  <a href="https://referenceerror.xyz/maki-duo/">Website</a> ·
  <a href="README.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/images/hero-split.png" alt="Split view: live-highlighted source on the left, offline preview on the right" width="900">
</p>

> The app UI is available in Simplified Chinese and English.

## Highlights

- **Fully offline diagrams** — Mermaid, Graphviz (WASM), Nomnoml, Markmap and KaTeX are bundled. Syntax errors keep the last valid diagram on screen instead of blanking the preview.
- **Three view modes** — editor only (`⌘1`), split with scroll sync (`⌘2`), preview only (`⌘3`), plus a detached preview window for a second display (`⇧⌘P`).
- **Edit right in the preview** — in preview-only mode (`⌘3`), double-click any block to edit its Markdown in place; the rendered result *is* the editor. See below.
- **Review-ready export** — continuous PDF with no page breaks (or A4), a self-contained single-file HTML, and a 2x retina long PNG for chat apps.
- **Editing power tools** — visual table editor, find & replace with regex, command palette (`⇧⌘K`) with custom commands, formatter and linter, smart paste, and rebindable shortcuts.
- **AI writing assistant (optional)** — a right-hand side panel that connects to a local Codex / Claude / ACP agent or an OpenAI-compatible API to re-layout, diagram, polish, and translate. Every change arrives as a reviewable diff before it touches your document. See below.
- **Local-first assets** — paste or drop images into `./assets/`, optional PicGo / PicList upload, relative-link navigation with back/forward history.
- **Native and light** — SwiftUI + AppKit, no Electron, no network required.

<p align="center">
  <img src="docs/images/diagrams.png" alt="Mermaid sequence diagram" width="820">
</p>

## Edit in the preview

No more flipping between source and rendered output. In preview-only mode (`⌘3`) the rendered document itself is editable.

- **Double-click to edit** — headings, paragraphs, lists, blockquotes, callouts, dividers and code blocks; or click the **Edit** button that appears on hover. Code and diagram blocks get a dedicated Edit button in their top bar (double-clicking a diagram still opens the zoomable lightbox).
- **Raw Markdown, instant render** — the block opens as an auto-sizing Markdown editor. `⌘↵` or clicking away saves, `Esc` cancels, `Tab` / `⇧Tab` indents, and emptying a block deletes it. Diagrams, math and theme styling re-render immediately.
- **Append anywhere** — click the “add a new block…” zone at the end of the document to keep writing.
- **Safe by design** — edits are written back to the exact source lines, preserving your line endings and Markdown hard breaks; CJK/IME composition is never committed mid-input; pending edits are flushed before Save, Save As and export.
- **Full undo** — `⌘Z` / `⇧⌘Z` work in preview mode, and formatting shortcuts (`⌘B`, `⌘I`, `⌘K`…) apply to the block you are editing.
- Existing preview gestures are unchanged: click a task checkbox, edit table cells, follow links, select text. Inline block editing is limited to the main window's `⌘3` mode, so split view, the second-display preview and exports stay untouched.

## AI assistant

The AI assistant is entirely optional — nothing is sent anywhere until you configure a backend and start a task.

- **Four workflows** — *Re-layout* (clean up headings, lists, tables, callouts), *Smart Diagram* (picks the best diagram type and validates that it renders locally before inserting), *Polish* (typos and fluency, technical tone, or concise rewrite), *Translate* (keeps code and assets; save as a sibling file or replace in place).
- **Fine-grained options** — Re-layout can *clean up formatting only* or *restructure*; Polish offers fluency & typos, engineering-spec tone, or concise; Translate handles ZH ⇄ EN, English, Simplified Chinese or Japanese, can translate diagram text too, and can insert a bilingual copy below the original; Smart Diagram lets you pick the type (sequence, flowchart, architecture, state machine, mindmap, topology DAG, ER, UML) or edit an existing diagram.
- **AI Repair for diagrams** — when a diagram has a syntax error, click **AI Repair** on it; the assistant fixes the syntax from the engine's error message and re-validates it locally.
- **Choose the scope** — send just the selection, the current diagram, the current section, or the whole document, or insert at the cursor.
- **Built-in guardrails** — code blocks, diagrams and image paths are locked during Polish / Translate (a response that drops protected content is rejected); unsafe scripts and click directives in generated diagrams are blocked; you're warned if the document changed during review.
- **Review every change** — edits show up as a diff; accept hunks one by one, accept all, or keep the original. You can refine with follow-up prompts, and the preview and second display update live.
- **Bring your own backend** — a local agent (Codex, Claude CLI, any standard ACP agent, or a custom command; installed agents are auto-detected and switchable from the panel) or an OpenAI-compatible API (Alibaba Bailian preset or any custom endpoint), with optional model and reasoning-effort overrides. API keys are stored in the macOS Keychain.

Configure it under **Settings › AI Assistant**.

## Install

1. Download the matching installer from [Releases](https://github.com/gexiaowei/maki-duo/releases/latest) (the `.dmg` opens a guided, Retina-ready installer window; the `.zip` is for manual deployment):
   - **Apple Silicon (M-series)**: `Maki-Duo-*-arm64.dmg`
   - **Intel**: `Maki-Duo-*-x86_64.dmg`
2. Open it and follow the installer window to drag **Maki Duo** into Applications.

Requires macOS 14 Sonoma or later. Separate Apple Silicon (`arm64`) and Intel (`x86_64`) builds are signed and notarized by Apple. Verify downloads with `shasum -a 256 -c SHA256SUMS.txt`.

## Build from source

Requires macOS 14+ and Xcode 15.3+ (Swift 5.10).

```bash
git clone https://github.com/gexiaowei/maki-duo.git
cd maki-duo
swift test                    # core unit tests
./scripts/build-app.sh        # builds dist/Maki Duo.app (ad-hoc signed)
open "dist/Maki Duo.app"
```

For signed and notarized releases, see [docs/RELEASING.md](docs/RELEASING.md).

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/gexiaowei/maki-duo/issues). Please run `swift test` before opening a PR.

## License

[MIT](LICENSE) © gexiaowei · Third-party open-source software and font notices are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
