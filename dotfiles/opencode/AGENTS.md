# Global instructions

## shell-gpui

When working in or on `~/lab/shell-gpui`, read
`/home/joao/lab/shell-gpui/AGENTS.md` before touching the shell. In short:

- Never start, stop or restart the live shell (`shell gpui|quickshell|toggle`,
  `pkill shell-gpui`) unless the user explicitly asks to apply a change.
- The bar, panels and OSDs are layer-shell surfaces; special workspaces cannot
  hide them. Test visually with `bin/agent-sandbox`.
- `bin/agent-sandbox rebuild` builds, installs and restarts the sandbox.
  `bin/agent-sandbox promote` is the only command that may restart the live
  shell, and only on request.
