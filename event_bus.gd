extends Node
## Шина событий: логика -> HUD/визуал.

signal toast(msg: String)
signal power_on
signal generator_progress(id: int, frac: float)
signal generator_done(id: int)
signal hook_state_changed(net_id: int, hooked: bool)
signal hook_timer(net_id: int, time_left: float)
signal match_over(survivors_win: bool)
signal cloud_changed(on: bool)
signal mor_changed(on: bool)
signal danger_changed(on: bool)
signal player_state(net_id: int, state: int)
signal hp_changed(net_id: int, hp: float)
signal boarded_changed(n: int)
