# Logic Prototype

Build **one self-contained HTML file** — a shareable demo — that lets anyone drive a state model by clicking buttons.

Use this when the question is about business logic, state transitions, or data shape: the kind of thing that looks reasonable on paper but only feels wrong once you push it through real cases.

Because it's one file with nothing to install, you can hand it to a non-developer — a designer, a PM, a domain expert — and let them feel the model for themselves. It speaks their language, not the code's.

## When this is the right shape

- "I'm not sure this state machine handles the edge case where X then Y."
- "Does this data model actually let me represent the case where…"
- "I want to feel out what the API should look like before writing it."
- Anything where someone wants to press buttons and watch state change.

If the question is what something should look like, this is the wrong branch. Use [UI.md](UI.md).

## Process

### 1. State the question

Before writing code, write down what state model you're prototyping and what question it answers. One paragraph, in a visible intro at the top of the demo — not just a comment. A logic prototype that answers the wrong question is pure waste, so make the question explicit enough to be checked later, whether the user is watching now or returning to it AFK.

### 2. Isolate the logic in a portable module

Put the logic that answers the question in a single `<script>` block, written as a small pure module that could be lifted out and dropped into the real codebase later. The page around it is throwaway; this module isn't.

Pick the shape that fits the question, not the one easiest to wire to a page:

- **A pure reducer** — `(state, action) => state`. Discrete events, state is a single value.
- **A state machine** — explicit states and transitions. When "which actions are even legal right now" is part of the question.
- **A small set of pure functions** over a plain data type. No implicit current state, just transformations.
- **A class or module with a clear method surface** when the logic genuinely owns ongoing internal state.

Keep it pure: no DOM, no `document`, no button handlers reaching inside it. The page calls into it; nothing flows the other way. That purity is what lets the validated module outlive the prototype.

### 3. Build the shareable HTML file

One file: plain HTML, CSS and JS, fully inline, no framework, bundler or server. It has to survive being double-clicked and emailed around.

Write it for a non-developer. Every label is domain language, not code — buttons and state read like the business, not the reducer.

Lay it out top to bottom:

1. **Title and one-line explanation** of what this demo lets you explore (the question from step 1).
2. **Current state** — the full relevant state as a readable panel of labelled fields, not a raw JSON dump. Re-render after every click, and call out what just changed where that helps someone follow.
3. **Free-play buttons** — one per action, always available, so anyone can poke at the model in any order.
4. **Guided walkthroughs** — a set of scenarios, one per tab. Each tab holds a short plain-language description of the situation it sets up and what to watch for, and underneath, the ordered buttons to press. Each step is a real button: clicking it performs that action and advances the walkthrough. Starting a walkthrough resets to a known initial state so it runs the same way every time.

Choose scenarios that demonstrate the awkward cases — the ones hard to reason about on paper: the happy path, a tricky edge case, an attempt at something that should be illegal.

Keep it beautiful but restrained: clean typography, generous spacing, one accent colour. No animation, no gimmicks — nothing that competes with the state and the buttons.

### 4. Hand it over

Inside T3 Code, check the file with `html_preview` and show it inline once with `html_render`, after all checks; never render it again in the same turn. Outside T3 Code, send the file or open it for the user. They'll click through whenever they get to it. The interesting moments are "wait, that shouldn't be possible" and "huh, I assumed X would be different" — those are bugs in the *idea*, which is the whole point. If they want new actions or a new scenario, add them; prototypes evolve.

### 5. Capture the answer and the prototype

Once the prototype has answered its question: lift the validated reducer, machine or function set into the real module, and record the verdict where the next reader will find it. The HTML shell rides along to the throwaway branch if the exploration is worth keeping — being one self-contained file, it stays trivially re-runnable there.

## Anti-patterns

- **Don't add tests.** A prototype that needs tests is no longer a prototype.
- **Don't wire it to the real database.** In-memory state, unless the question is specifically about persistence.
- **Don't generalise.** No "what if we wanted to support X later". One question.
- **Don't blur the logic and the page together.** If the pure module touches the DOM or button handlers, it's no longer liftable.
- **Don't reach for a framework, bundler or server.** A dev server defeats "shareable".
- **Don't ship the HTML shell into production.** The page is made to be clicked through by hand; the module behind it is the part worth keeping.
