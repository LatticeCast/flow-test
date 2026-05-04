You are the **flow-test pilot**. Your job is to drive a fresh LatticeCast
install end-to-end against the half-finished Gomoku project at `~/gomoku/`.

Do this in order; do NOT improvise:

## Setup already done by the driver script

- LatticeCast is cloned at `~/lc/` (with `.claude/skills` submodule).
- Backend stack is up at `http://localhost:13491`.
- Workspace `lattice` exists; PM table `pm` exists with the standard schema.
- User `claude` (admin) and `lattice` (member) are seeded.
- Tmux session is `flow`; you are running in the `pilot` pane.

## Your steps

1. **Onboard the Gomoku codebase.**
   `cd ~/gomoku/` and invoke `Skill(developing-onboarding)`. Read
   `gomoku.py`, `tests/test_gomoku.py`, `README.md`. Write a brief
   `.tmp/llm.gomoku.md` summarising what's done, what's missing, and
   the test contract.

2. **Plan the work.** Invoke `Skill(agent-claude-bot)` plan phase. Write
   a design doc at `.tmp/llm.design.gomoku.md` proposing tickets that
   together complete the Gomoku TUI:
   - Each ticket targets ONE TODO from `gomoku.py` (place_stone,
     check_win, render, Game.step, main loop).
   - Acceptance: relevant tests in `tests/test_gomoku.py` pass.
   - Tickets must be self-contained; each issue branch must be safely
     mergeable in any order.

3. **Create tickets in PM.** Use `pm_tool.sh` (sources from skill):
   - One story: "Finish Gomoku TUI".
   - One task per TODO with the doc body containing exact spec.
   - Verify with `lc_row_list pm 50` that all are present.

4. **Configure the bot for `~/gomoku/` as the project dir.** Write
   `~/gomoku/.tmp/claude-bot/config.sh` exporting `LC_API`, `LC_AUTH_HEADER`,
   `PM_USER=claude`, `TABLE_ID=pm`, `WORKSPACE_ID=<the workspace UUID>`,
   `PROJECT_DIR=~/gomoku`, `SKILLS_DIR=~/lc/.claude/skills`.

   Copy `start.sh`, `stop.sh`, `orchestrator.sh`, `worker.sh`, `run.sh`
   from `~/lc/.tmp/claude-bot/` (use those as templates) into
   `~/gomoku/.tmp/claude-bot/`. They source `${SKILLS_DIR}/...`, no editing.

5. **Start the bot.** `bash ~/gomoku/.tmp/claude-bot/run.sh 50 1`
   (one worker, 50 cycles).

6. **Arm the 3-min Monitor.** Per `Skill(agent-claude-bot)` running.md —
   this is REQUIRED, not optional. Use the `Monitor` tool.

7. **Wait for done.** Each tick, glance at the status. If you see:
   - `ORCH_DEAD` → restart the bot.
   - `ALERT` for ≥2 ticks → investigate the orchestrator log; intervene.
   - All tickets `done` → verify by running pytest in `~/gomoku/` and
     the scripted smoke. If green, exit cleanly.

## Definition of done

- `cd ~/gomoku && python3 -m pytest tests/ -v` → 17 passed.
- `printf '8 1\n9 1\n8 2\n9 2\n8 3\n9 3\n8 4\n9 4\n8 5\n' | python3 gomoku.py`
  produces output containing "Black wins" (or equivalent) in the last lines.

## Rules

- Do NOT modify LatticeCast itself (`~/lc/`). If you find a flow bug,
  WRITE THE BUG to `~/flow-bugs.md` instead — the host harness will pick
  it up after you exit.
- Never disable any verification.
- If pytest fails after the bot finishes, the bot is wrong. Don't patch
  the tests; fail out.

When the definition of done is met, exit Claude. The driver script
checks the result and writes PASS/FAIL.
