# Flow Test — End-to-End Meta Verification

Reliability test for the **entire** LatticeCast + claude-bot pipeline:
fresh KVM → `git clone --recursive` → docker stack up → seed PM → pilot
Claude plans tickets → bot workers implement → done criteria verified.

If this passes from a clean snapshot, the human-facing onboarding flow
works. If it fails, the bug is reproducible at the snapshot level.

## Architecture (nested tmux)

```
┌─ host shell ────────────────────────────────────────────────────────┐
│  tmux (host)  session=vm-flow                                       │
│   └─ window: driver — `ssh vm 'sudo /usr/local/bin/run-flow-test.sh'│
│                                                                     │
│      ┌─ KVM guest (Ubuntu 24.04) ─────────────────────────────────┐ │
│      │  tmux (vm)  session=flow                                   │ │
│      │   ├─ window: provision  — git clone, docker up, seed       │ │
│      │   ├─ window: pilot      — `claude` reading test-prompt.md  │ │
│      │   │     └─ pilot starts claude-bot in its own tmux:        │ │
│      │   │         tmux session=LatticeCast-bot                   │ │
│      │   │           ├─ orch                                      │ │
│      │   │           ├─ w1-task-N                                 │ │
│      │   │           └─ w2-bug-M                                  │ │
│      │   └─ window: monitor    — 3-min health ticks               │ │
│      └────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────┘
```

You can `tmux attach -t vm-flow` on host to watch the ssh stream, then
inside the VM `tmux attach -t flow` to switch between provision / pilot
/ monitor windows live.

## Layout

```
.tmp/flow-test/
├── README.md                  ← this file
├── vm-baseline-setup.md       ← one-time manual KVM image setup
├── host/
│   └── run-test.sh            ← `virsh snapshot-revert` + ssh wrapper
└── vm/
    ├── run-flow-test.sh       ← driver inside the VM (tmux + pilot)
    ├── test-prompt.md         ← 7-step prompt the pilot Claude reads
    └── gomoku-half/           ← seed source (no .git): pilot must build & test
        ├── README.md
        ├── gomoku.py          ← TODO stubs: place_stone, check_win, render, step
        └── tests/test_gomoku.py
```

## Running a test

Once the KVM baseline snapshot exists (see `vm-baseline-setup.md`):

```bash
cd .tmp/flow-test/host
./run-test.sh
```

That:
1. Reverts `lattice-flow-test` VM to snapshot `gomoku-baseline`.
2. Waits for sshd, opens host tmux session `vm-flow`.
3. ssh's into the VM and runs `/usr/local/bin/run-flow-test.sh`.
4. Blocks until the driver exits (max 4h).
5. scp's `/var/log/flow-test.log`, `~/flow-bugs.md`, `~/lc/.tmp/out/`
   back to `~/flow-test-logs/run-${TIMESTAMP}/`.
6. Greps for `flow-test PASS` → exit 0/1.

## Done criteria (pilot must reach this)

- All 17 tests in `~/gomoku/tests/test_gomoku.py` pass under `pytest -q`.
- Scripted smoke (Black wins on a forced 5-in-a-row) prints `Winner: B`.
- `flow-bugs.md` may exist with notes the pilot hit during the run, but
  it must NOT contain modifications to `~/lc/`.

If the pilot can't finish: it commits partial work, leaves notes in the
ticket doc, sets PM status to `review`, and exits. The `[FAIL]` log
plus `flow-bugs.md` is the bug report.

## Why this design

- **Snapshot revert**, not VM rebuild — every run starts from a known
  byte-identical filesystem. Network state, claude login, package cache
  all reset cleanly.
- **No `.git` in seed source** — pilot must `git init` in `~/gomoku/`,
  exercising the same first-touch path a human would.
- **Pilot is a real Claude session**, not a script — verifies the
  `Skill(agent-claude-bot)` docs are actually followable.
- **Don't-touch rule**: pilot writes to `~/flow-bugs.md` if LatticeCast
  itself has a bug. Modifying `~/lc/` would let the test "fix" the
  thing it's supposed to be testing.
