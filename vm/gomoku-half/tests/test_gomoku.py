"""Acceptance tests for gomoku.py.

Run: python -m pytest tests/ -v

The 半成品 starter fails most of these. A finished implementation
passes them all. This is the bot's "done" criterion.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gomoku import BOARD_SIZE, Board, Game, Player


# ── Board.place_stone ────────────────────────────────────────────────────

def test_place_stone_writes_cell():
    b = Board()
    assert b.place_stone(7, 7, Player.BLACK) is True
    assert b.cells[7][7] is Player.BLACK


def test_place_stone_rejects_occupied():
    b = Board()
    assert b.place_stone(0, 0, Player.BLACK) is True
    assert b.place_stone(0, 0, Player.WHITE) is False
    assert b.cells[0][0] is Player.BLACK


def test_place_stone_rejects_out_of_bounds():
    b = Board()
    assert b.place_stone(-1, 0, Player.BLACK) is False
    assert b.place_stone(0, BOARD_SIZE, Player.BLACK) is False
    assert b.place_stone(BOARD_SIZE, BOARD_SIZE, Player.BLACK) is False


# ── Board.check_win ──────────────────────────────────────────────────────

def test_check_win_horizontal():
    b = Board()
    for c in range(5):
        b.place_stone(7, c, Player.BLACK)
    assert b.check_win(Player.BLACK) is True
    assert b.check_win(Player.WHITE) is False


def test_check_win_vertical():
    b = Board()
    for r in range(5):
        b.place_stone(r, 3, Player.WHITE)
    assert b.check_win(Player.WHITE) is True


def test_check_win_diagonal_down_right():
    b = Board()
    for i in range(5):
        b.place_stone(i, i, Player.BLACK)
    assert b.check_win(Player.BLACK) is True


def test_check_win_diagonal_down_left():
    b = Board()
    for i in range(5):
        b.place_stone(i, 4 - i, Player.WHITE)
    assert b.check_win(Player.WHITE) is True


def test_check_win_only_4_no_win():
    b = Board()
    for c in range(4):
        b.place_stone(7, c, Player.BLACK)
    assert b.check_win(Player.BLACK) is False


def test_check_win_5_with_break_no_win():
    b = Board()
    for c in [0, 1, 2, 4, 5]:        # gap at col 3
        b.place_stone(7, c, Player.BLACK)
    assert b.check_win(Player.BLACK) is False


# ── Board.render ─────────────────────────────────────────────────────────

def test_render_shows_empty_dots():
    out = Board().render()
    assert "TODO" not in out
    # at least one dot per empty row × column
    assert out.count("·") >= BOARD_SIZE * BOARD_SIZE


def test_render_shows_stone_marks():
    b = Board()
    b.place_stone(0, 0, Player.BLACK)
    b.place_stone(0, 1, Player.WHITE)
    out = b.render()
    assert "●" in out
    assert "○" in out


# ── Game.step ────────────────────────────────────────────────────────────

def test_game_step_alternates_players():
    g = Game()
    assert g.current is Player.BLACK
    ok, _ = g.step(7, 7)
    assert ok
    assert g.current is Player.WHITE
    ok, _ = g.step(7, 8)
    assert ok
    assert g.current is Player.BLACK


def test_game_step_rejects_occupied():
    g = Game()
    g.step(7, 7)               # B
    ok, msg = g.step(7, 7)     # W tries same cell
    assert ok is False
    assert g.current is Player.WHITE  # turn did NOT advance


def test_game_step_sets_winner_on_5_in_a_row():
    g = Game()
    # B at row 7, columns 0..4; W at row 8, columns 0..3 (no win)
    moves = [(7, 0), (8, 0), (7, 1), (8, 1), (7, 2), (8, 2),
             (7, 3), (8, 3), (7, 4)]
    for r, c in moves:
        g.step(r, c)
    assert g.winner is Player.BLACK


# ── Game.parse_move ──────────────────────────────────────────────────────

def test_parse_move_one_indexed_to_zero_indexed():
    g = Game()
    assert g.parse_move("1 1") == (0, 0)
    assert g.parse_move("15 15") == (14, 14)


def test_parse_move_invalid_returns_none():
    g = Game()
    assert g.parse_move("0 0") is None       # 1-indexed lower bound
    assert g.parse_move("16 1") is None      # > 15
    assert g.parse_move("hello") is None
    assert g.parse_move("1") is None
    assert g.parse_move("") is None
