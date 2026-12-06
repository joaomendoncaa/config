---
name: figma
description: >
  Use when reading or editing Figma files: inspecting frames, type, variables or
  components, implementing a design in code, or creating/editing canvas objects.
  Triggers: figma, figma.com link, design file, implement this design.
---

# Figma

Read with the API, write with the browser. There is no write API here, so don't
look for one — and don't reach for the official Figma MCP (allowlisted clients
only) or a plugin bridge (needs the desktop app; Linux has none).

- Read: `tools.figma.*` — Framelink MCP, read-only, 2 tools.
- Write: `browse`, driving the user's signed-in Chrome.
- Token: `~/.local/share/figma-mcp/token`, pulled in as `{file:...}`. Never
  inline it — `opencode.json` is symlinked into a git repo. Raw REST:
  `curl -H "X-Figma-Token: $(cat ~/.local/share/figma-mcp/token)"`.

## Reading

Prefer a frame over the whole file: `get_figma_data({fileKey, nodeId})`.
URL `?node-id=1105-29` is node `1105:29` (dash → colon).

`absoluteBoundingBox` on TEXT is the text box, wider and taller than the
glyphs. Treat API geometry as a starting guess, not truth.

## Writing

1. Open `https://www.figma.com/design/<key>/?node-id=<id>` — deep links select
   and zoom. Wait for `Share`.
2. Pick a shape key (`o` ellipse, `r` rectangle, `t` text), click inside the
   frame, then set X/Y/W/H/Color in the inspector.
3. To move a page-level node into its frame: `Ctrl+X` → open the frame's deep
   link → `Ctrl+V`. It keeps its visual position.

**Field rule.** Never click a field from remembered coordinates — the panel
shifts. Find it live, then verify focus before typing:

```js
document.querySelector('input[aria-label="X-position"]').getBoundingClientRect()
document.activeElement.getAttribute('aria-label')  // must match, else re-locate
```

A stray `Ctrl+A` with canvas focus selects every layer, and the next keystroke
mutates all of them. Recover with `Ctrl+Z` and check the file via the API.

## Verifying

Never judge placement from a zoomed screenshot — it lies about a line's worth
of offset. Export the frame and look at it. This renders frame children only,
so it also proves nesting:

    GET https://api.figma.com/v1/images/$KEY?ids=<frameId>&format=png&scale=0.3

## Limits

`GET file`, `GET file nodes` and `GET image` are all Tier 1, the most restricted
tier — single digits to ~20 per month on Starter, and overages have locked
files out for days. One frame per call; no polling or per-frame loops. Browser
driving is unmetered, so do repeated manipulation in the UI.
