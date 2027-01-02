# ruili-sart segment43 RESULT (2027-01-02)

ococ194 TUI interactive pty verification.
Base 71282bc4 seg42, no code change.
Binary seg42-out/ococ194-seg42-stripped
36,611,800B, isolated HOME per case,
pty 120x40 TERM=xterm-256color,
no real credentials (API key/token env
stripped). Artifacts
~/workspace/rattle-refactor/seg43-out/
(pty_tui.py, *.raw captures,
pty-results1/2.json).

## Full TUI (no args)

First byte 0.030-0.041s. First screen
renders: dependency check list, opencode
banner, prompt "Ask anything...",
"Build - big-pickle opencode",
"shift+tab agents  ctrl+p commands",
version 2.6.6, spinner "Loading
session.../Finishing startup...".
Settle capture 9,522B (6s cap, spinner/
update banner keeps emitting; banner
"/update to install v2.7.0" appeared --
app-side update check, not driven here).
- Ctrl-C on empty prompt: exit rc0 in
  0.035s, no SIGKILL.
- q: typed into prompt (not an exit
  key, app behaviour); Ctrl-C clears
  input, second Ctrl-C exits rc0 0.073s.
- type "hi" + backspace renders; Ctrl-C
  x2 exits rc0 0.079s.

## mini TUI

First byte 0.030-0.033s, settle 1,671B
in ~2.1s: "oc mini v2.6.6", prompt
"Ask anything, / for commands, @ for
context...", "Build - Big Pickle -
OpenCode - ctrl+p menu".
- Ctrl-C: "Press ctrl+c again to exit",
  second Ctrl-C exits rc0 0.033s.
- q typed into prompt; Ctrl-C clears,
  Ctrl-C prompts, third Ctrl-C exits
  rc0 0.085s.

No crash in any case; q-first runs that
stopped after one Ctrl-C were killed by
exact PID only to end the probe, root
cause shown to be app input-clear /
confirm-exit behaviour, not a hang.
No ococ194 processes left after.

## 478 spot check

Every-32nd sample, 15 cases, same
calibre/compiler as seg42:
match10 / both_reject4 / timeout_both1
(server_src, classified seg29) /
silent0, 11.3s. Identical to seg35-42
samples, no regression (no code change
this segment).

## Registered, not fixed

- Real model/session conversation still
  untested (needs credentials/network,
  out of scope here).
- App update-check banner observed;
  network behaviour of the app itself
  not audited.
- provider+weak-state still default
  off; whole-SA 64MiB cap unchanged.
