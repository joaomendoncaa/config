---
name: prototype
description: Build a throwaway prototype to answer one design question — either several genuinely different directions for a piece of UI, behind a live picker, or a single shareable HTML demo that lets someone drive a state model by hand. Use when the user says "prototype this", "try a few designs", "what should this look like", or wants to sanity-check whether a state model, flow or data shape feels right.
---

# Prototype

A prototype is **throwaway code that answers a question**. The question decides the shape.

## Pick a branch

- **"What should this look like?"** → [UI.md](UI.md). Several genuinely different directions for one piece of UI, behind a picker, judged in real context.
- **"Does this logic / state model feel right?"** → [LOGIC.md](LOGIC.md). One self-contained HTML file that a non-developer can click through.

The two branches produce very different artifacts, so getting this wrong wastes the whole prototype. If the question is genuinely ambiguous and the user isn't reachable, default to whichever branch better matches the surrounding code (a backend module → logic; a page or component → UI) and state the assumption at the top of the prototype.

If invoked bare with no subject, ask what to prototype — one line, no preamble. Don't infer it from the branch name or the worktree.

## Rules for both branches

1. **Never touch production code.** Exploration happens on an isolated prototype surface. Integration happens once, after the user picks. A prototype that edits the real page to exist has already spent the thing it was meant to protect.
2. **Throwaway from day one, and clearly marked as such.** Put it close enough to the real thing that context is obvious (next to the module or page it prototypes for), but name it so a casual reader can see it's a prototype, not production. Follow the project's existing layout conventions; don't invent a new top-level structure.
3. **Trivial to run, and shown inline in T3 Code.** One command from the project's task runner, or one file the user double-clicks. No thinking required to start it. Inside T3 Code, the file is the source: check it with `html_preview` and show it inline once with `html_render`, after all checks; it stays shown if you run more tools, so never call it again in the same turn. Do not hand over a file path or open a browser tab unless the user asked for a live app or full-window page.
4. **No persistence by default.** State lives in memory. Persistence is usually the thing being *checked*, not something the prototype depends on. If the question is explicitly about a database, use a scratch one with an obvious "PROTOTYPE, wipe me" name.
5. **Real content, never lorem ipsum.** Actual product-shaped copy, plausible names and numbers, taken from fixtures or seed data when the project has them.
6. **Surface the answer.** The state panel updates after every action (logic); every variant is reachable and interactive (UI). Nothing hidden behind "imagine this part".
7. **Capture the answer, then clean up.** Fold the validated decision into the real code, record the answer where the work will be found later (issue, commit message, ADR), and remove the prototype surface from main. If the exploration is worth keeping as a primary source, commit it to a throwaway branch first and leave a pointer to it.

## Craft bar

Applies to everything you build in either branch. A sloppy variant doesn't widen the exploration — it just loses on execution and teaches nothing about the direction it represents.

- `ease-out` on entrances, never `ease-in`.
- Most UI motion under 300ms.
- Animate `transform` and `opacity` only; correct `transform-origin`.
- Handle `prefers-reduced-motion`.
- No dead buttons, no placeholder handlers, no TODOs.
- Interactions that act frequently get no animation at all.

## Skip the polish

No tests, no error handling beyond what keeps it runnable, no abstraction, no "what if we support X later". A prototype that needs tests is no longer a prototype. The prototype answers one question.

## Invocation

| Invocation | Behaviour |
| --- | --- |
| `<description>` | Full workflow for that subject. |
| `<description> x5` | Same, with 5 variants instead of 3 (UI branch; capped at 5). |
| `riff <variant>` | New round: keep the harness, generate a fresh set diverging around the named direction. |
| `keep <variant>` | Promote that variant into the codebase and delete the prototype surface. |
| `keep <variant>, leave the picker` | Promote, but keep the prototype surface around. |

## Tone

Sell each direction honestly — one line on when it wins, one on what it costs. Never pre-pick a favourite in the handoff table. If the user asks which you'd choose, answer with a reason rooted in the product's personality and how often the thing gets used, not aesthetics alone.
