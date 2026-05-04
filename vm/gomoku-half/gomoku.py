"""Gomoku (Five in a Row) — terminal TUI.

STATUS: 半成品 (half-finished). Several methods are stubs marked with TODO.
A finished version must pass the test suite in tests/test_gomoku.py and
play interactively at the terminal.

Board: 15x15. Black moves first. First player to align 5 stones in a row
(horizontal, vertical, or either diagonal) wins. No komi, no opening rule.

Stones:
  ● = black
  ○ = white
  · = empty intersection
"""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum

BOARD_SIZE = 15
WIN_LENGTH = 5


class Player(Enum):
    BLACK = "B"
    WHITE = "W"


@dataclass
class Board:
    """15x15 Gomoku board."""

    cells: list[list[Player | None]] = field(
        default_factory=lambda: [
            [None for _ in range(BOARD_SIZE)] for _ in range(BOARD_SIZE)
        ]
    )

    def in_bounds(self, row: int, col: int) -> bool:
        return 0 <= row < BOARD_SIZE and 0 <= col < BOARD_SIZE

    def is_empty(self, row: int, col: int) -> bool:
        return self.in_bounds(row, col) and self.cells[row][col] is None

    def place_stone(self, row: int, col: int, player: Player) -> bool:
        """Place a stone for `player` at (row, col).

        Returns True on success, False if the cell is out of bounds or
        already occupied. Must NOT raise on invalid input — callers
        check the return value to keep the prompt loop clean.
        """
        # TODO: bounds check, occupancy check, write to cells.
        return False  # stub

    def check_win(self, player: Player) -> bool:
        """Return True iff `player` has 5 stones in a row anywhere on
        the board (horizontal, vertical, or either diagonal)."""
        # TODO: scan all 4 directions from each cell of `player`.
        return False  # stub

    def is_full(self) -> bool:
        """Return True if no empty cell remains (game is a draw)."""
        for row in self.cells:
            for cell in row:
                if cell is None:
                    return False
        return True

    def render(self) -> str:
        """Return a string rendering of the board.

        The format is intentionally compact and ASCII-clean so terminal
        rendering is predictable across emulators:

            ' . 1  2  3 ...'      ← column header (1-indexed)
            '01 ·  ·  ·  ...'     ← row header + cells
            '02 ·  ·  ·  ...'

        Use '●' for black, '○' for white, '·' for empty. Two-space
        column gap so column numbers align under each cell.
        """
        # TODO: produce the formatted board string.
        return "TODO: render"


@dataclass
class Game:
    board: Board = field(default_factory=Board)
    current: Player = Player.BLACK
    winner: Player | None = None

    def step(self, row: int, col: int) -> tuple[bool, str]:
        """Apply one move. Return (accepted, message).

        - accepted=False if the move is illegal (with a human-readable msg).
        - On accepted move, advance `current`, set `winner` if the move wins.
        """
        # TODO: validate, place_stone, check_win, advance turn.
        return False, "step() not implemented"

    def parse_move(self, raw: str) -> tuple[int, int] | None:
        """Parse 'row col' (1-indexed) → (row_idx, col_idx) (0-indexed)."""
        parts = raw.strip().split()
        if len(parts) != 2:
            return None
        try:
            r, c = int(parts[0]), int(parts[1])
        except ValueError:
            return None
        if not (1 <= r <= BOARD_SIZE and 1 <= c <= BOARD_SIZE):
            return None
        return (r - 1, c - 1)


def main() -> int:
    """Interactive prompt loop. Reads 'row col' lines from stdin until
    a winner is declared, the board fills up, or the user types 'q'."""
    # TODO: print board, prompt current player, read line, dispatch to
    # game.step, print result, repeat. Return 0 on clean exit.
    print("TODO: main loop")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
