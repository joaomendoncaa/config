---
name: visualize
description: Use whenever the user says visualize, visualise, "inline", or asks for a chart, graph, diagram, tree, map, mockup, illustration, or prototype. Shows a self-contained HTML page inline in the thread.
---

# Visualize inline

One self-contained HTML page: inline `<style>`/`<script>`, theme variables on `:root` (`--background`, `--foreground`, `--muted`, `--card`, `--border`, `--accent`, `--chart-1..6`, `--font-sans`, `--font-mono`), transparent `html`/`body`, fluid width, fixed px chart heights. Never `vh` (rejected), `height: 100%`, ASCII art, Mermaid, a code block, a file path, or a browser tab.

1. `html_preview({ path | html })` — fix console errors and overflow; check `width: 390` if mobile matters.
2. `html_render({ path | html, title, height: contentHeight })` **once**, after all checks. It stays above your reply even if you run more tools; never call it again in the same turn.
3. Final reply says only what the page doesn't (caveats, sources).

These are T3 tools. If they are absent from your tool list (OpenCode defers them), load them first: `search({ query: "html_preview html_render" })` inside `execute`, then call `tools["t3-code-…"].html_preview(...)`.

Use `preview_open` instead only when the user asks for a live app, dev server, or full-window tab. For design exploration rounds, use the `prototype` skill and still render the picker inline each round.
