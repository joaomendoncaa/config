# UI Prototype

Build **several genuinely different versions** of one piece of UI, put them behind a picker, and let the user flip through them live and choose a winner.

The entire value of this branch is **divergence**. Three tints of the same idea waste the picker: the user learns nothing by flipping between them. Each variant must be a direction you could defend shipping on its own.

This branch does not review existing UI, plan fixes for it, or choose dependencies. It answers "what should this look like".

## Phase 1 — Scope

One thing per run. If the description spans several components ("the dashboard"), narrow it: pick the single highest-leverage piece, say which and why, and offer the rest as follow-up runs.

Restate the brief in one sentence: what the thing is, where it will live, what it must do.

## Phase 2 — Recon

Map the ground the variants must stand on before designing anything:

- **Stack**: framework, styling system (Tailwind, CSS modules, vanilla), motion library if any.
- **Tokens**: colours, radii, spacing, fonts, easing and duration variables. Variants use these — sharing the project's tokens is not convergence, it's what makes each variant feel native to the product.
- **Personality**: playful consumer app or crisp dashboard? This bounds how far the boldest direction may go.
- **Content**: real copy, real names, real numbers, from fixtures or seed data. Never lorem ipsum.
- **Context**: where the piece renders — against what background, beside what neighbours, at what sizes.

If there is no project (empty directory, or the user is just exploring), skip to the standalone branch in Phase 4 and pick a restrained default look: neutral greys, one accent, system font stack.

## Phase 3 — Choose directions

Default **3 variants**; up to 5 when the user asks (`x5`) or the design space is genuinely wide. More than 5 dilutes the comparison.

Before writing any code, list the set — a name and an axis for each. Names describe the direction ("Quiet", "Editorial", "Playful", "Dense"), never "Option A/B/C". The axis is one of: layout, density, personality, motion, interaction model.

If two proposed directions would differ only in accent colour or copy, they are one direction. Replace one with a real alternative — different layout, different information hierarchy, different primary affordance, different motion story.

**Completion criterion:** every variant has a name and a stated axis, and no two variants share an axis position.

## Phase 4 — Build the harness

### Where it lives

Pick the branch that gives the most realistic context without touching production code:

- **Hosted in an existing page's context (preferred when a host exists).** Create a dedicated prototype surface — `/prototype/<slug>`, or the framework's equivalent — that *reuses* the real page's chrome, data fetching, layout and density, and swaps only the piece under exploration. The real route stays untouched. A variant judged in an empty shell looks fine in ways it isn't; a variant judged against the real sidebar, header and data does not.
- **Editing the live route** is only acceptable when the user explicitly asks to compare in place. Then gate on `?v=<n>`, keep production files otherwise unchanged, and hide the picker in production builds (`process.env.NODE_ENV !== 'production'` or equivalent).
- **No project / static context.** A single self-contained HTML file — inline CSS and JS. The file is the source; inside T3 Code show it inline with `html_preview` then `html_render`, otherwise the user opens it directly in a browser.

### The stage

Render **one variant at a time, full size, in realistic surrounding context**: a toast needs a page behind it, a card needs siblings, a button needs a form. Side-by-side thumbnails distort spacing and scale; never judge UI at postage-stamp size.

Switching is instant. Flipping is a 100+ times per session action, so by the frequency rule the variant swap gets no transition. Switching re-mounts the variant so entrance animations re-run.

### The picker

Load [PICKER.md](PICKER.md) now and copy its markup, styles and wiring **verbatim**. Its look is not a design decision: it is fixed chrome, identical across every project, never restyled with the project's tokens. Its only permitted variation is `data-position="top"` when a variant owns the bottom-centre of the screen.

Everything else in the harness is yours; the picker is not.

## Phase 5 — Verify and hand off

Run the harness. Flip through every variant yourself before showing it to the user: each renders, each interaction responds, each variant is distinguishable from the others at a glance, and the console is clean. If browser tooling is available, screenshot each variant. Inside T3 Code, show the picker inline once with `html_preview` then `html_render`, after all checks; never render it again in the same turn.

Then present the set and **stop — the choice belongs to the user**:

| # | Variant | Axis | When it's the right choice | Its cost |
| --- | --- | --- | --- | --- |
| 1 | Quiet | Minimal motion, borders over shadows | The product is a daily-use tool | Least memorable |
| 2 | Editorial | Large type, generous whitespace | The moment deserves weight | Eats vertical space |

Close with where the picker is running (inline render, URL or file path) and the keys to flip.

**Completion criterion:** every variant is reachable from the picker and behaves correctly; no console errors; the table names each variant's tradeoff honestly.

## Phase 6 — Promote on selection

When the user picks:

1. Integrate that variant where it belongs, following the project's existing conventions — file layout, naming, token usage. The variant was written under prototype constraints, so rewrite it properly rather than pasting it.
2. Delete the prototype surface and its picker.
3. Record the answer: which direction won and why, where the next reader will find it.

If the user wants another round instead, keep the harness and run Phase 3 again, diverging *around* the direction they gravitated to.

## Anti-patterns

- **Variants that differ only in colour or copy.** That's a tweak, not a direction.
- **Sharing a layout between variants.** A shared `<Header>` is fine; a shared `<Layout>` defeats the point — each variant must be free to throw the layout out.
- **Variants in a vacuum.** An empty route hides design problems a populated one exposes.
- **Wiring variants to real mutations.** Read-only is fine. If a variant needs to mutate, point it at a stub: the question is what it should look like, not whether the backend works.
- **A picker with two real directions padded to three.** Cut the converged one and say so.
- **Pre-picking a favourite in the handoff table.**
