# Acknowledgments

This project is a thin wrapper around — and a small patch on top of —
**[modlens](https://github.com/liustack/modlens)**, an excellent CLI toolkit
by **Leon Liu (liustack)** that converts images into structured JSON evidence
(OCR, layout, semantics) for text-only LLMs.

- **Original project:** <https://github.com/liustack/modlens>
- **npm package:** [`@liustack/modlens`](https://www.npmjs.com/package/@liustack/modlens)
- **License:** MIT — Copyright (c) 2026 Leon Liu (liustack) — see [`LICENSE.modlens`](LICENSE.modlens)

## What comes from modlens and what is ours

| Part | Origin |
| --- | --- |
| Image reading, OCR, layout, semantics, the Gemini API provider (`executeGeminiApi`) | **modlens** (`dist/main.js`) — not copied into this repo; it runs from the installed modlens package |
| The **patch** applied to modlens's `executeGeminiApi` (429 → key rotation) | a **derivative modification** of modlens source (see [`PATCH.md`](PATCH.md)); distributed under modlens's MIT license with attribution |
| `scripts/rotate.ps1`, `scripts/ml.ps1`, `scripts/patch.ps1`, docs | **this project** — MIT, see [`LICENSE`](LICENSE) |

## Other thanks

- **DeepSeek Harness (dsh)** — the agent harness this targets
  (<https://github.com/deepseek-ai/dsh>); modlens ships a native dsh plugin.
- The modlens author's [INSTALL.md](https://github.com/liustack/modlens/blob/main/INSTALL.md)
  and [harness-setup.md](https://github.com/liustack/modlens/blob/main/docs/harness-setup.md)
  documented the dsh plugin install flow this project builds on.

If you find this project useful, please star the upstream
[modlens](https://github.com/liustack/modlens) — the real work lives there.
