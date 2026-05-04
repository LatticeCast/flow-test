# Gomoku TUI — 半成品

A 15×15 Gomoku (Five-in-a-Row) terminal game in Python. **It's intentionally
unfinished.** Your job: complete the stubs and make every test in
`tests/test_gomoku.py` pass, plus produce a playable interactive prompt loop.

## What's done

- Board / Game / Player data structures (`gomoku.py`).
- Bounds + occupancy helpers (`Board.in_bounds`, `Board.is_empty`, `Board.is_full`).
- Move parser (`Game.parse_move`).
- 17 acceptance tests in `tests/test_gomoku.py` defining the contract.

## What's missing (search `# TODO`)

| Method | Behavior |
|---|---|
| `Board.place_stone` | Bounds check + occupancy check + write the cell. Return True/False. |
| `Board.check_win` | Scan 4 directions from each cell of `player`; return True iff 5 in a row. |
| `Board.render` | ASCII board with `●` `○` `·` and 1-indexed row/column headers. |
| `Game.step` | Validate, place, check win, advance current player. |
| `main` | Print board → prompt current player → read line → dispatch → repeat. Quit on `q` or once `winner` is set. |

## Done criteria

```bash
python -m pytest tests/ -v       # all 17 tests green
python gomoku.py                  # plays interactively, asks "row col"
```

A scripted smoke (used by the flow test):

```bash
# Black wins by horizontal: row 8 cols 1..5
printf '8 1\n9 1\n8 2\n9 2\n8 3\n9 3\n8 4\n9 4\n8 5\n' | python gomoku.py \
  | tail -3
# expected: "Black wins!" or similar in the last line
```

## Constraints

- Python 3.10+ stdlib only — no third-party deps.
- Don't change the public method signatures in `gomoku.py` (tests pin them).
- Don't rename `cells`, `current`, `winner`, `BOARD_SIZE`, `WIN_LENGTH`.
- Render must produce stable output (no random ordering); tests count
  characters.
