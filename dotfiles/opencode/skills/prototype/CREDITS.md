# Credits

This skill is a vendored merge of two MIT-licensed skills, rewritten as one. It is maintained locally; upstream updates are not tracked automatically — re-merge by hand if either source changes materially.

## Sources

**Matt Pocock — `prototype`**
`github.com/mattpocock/skills`, `skills/engineering/prototype` · MIT
https://github.com/mattpocock/skills

Taken from it:
- The two-branch entry point (logic vs. UI) and the rule that the question decides the shape.
- The whole logic branch (`LOGIC.md`), essentially intact.
- Throwaway discipline: no production edits, trivial to run, no persistence, surface the state, capture the answer.
- Judging UI in real context, and the anti-patterns about shared layouts, mutations, and promoting prototype code verbatim.

**Emil Kowalski — `prototype`**
`github.com/emilkowalski/skills`, `skills/prototype` · MIT
https://github.com/emilkowalski/skills

Taken from it:
- The picker spec (`PICKER.md`), verbatim — markup, styles, keyboard contract, `?v=` persistence, replay.
- Named directions on an explicit axis, and the anti-convergence rule that kills variants differing only in colour or copy.
- The craft bar applied per variant (easing, sub-300ms motion, transform/opacity, reduced motion).
- The phase workflow with completion criteria, the honest tradeoff table at handoff, and never pre-picking a favourite.
- Invocation variants (`x5`, `riff`, `keep`).

## What was resolved, not copied

The two sources disagree on one point: Pocock renders variants *on the existing route* gated by a URL param, while Emil forbids touching production code at all. This version defaults to a dedicated prototype surface that reuses the real page's chrome, data and density — real context with no production edits — and allows in-place `?v=` editing only on explicit request, with the picker gated out of production builds.
