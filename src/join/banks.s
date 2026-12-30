; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Quote's code has a bank of its own: the engine's bank does not hold the engine, him and the weapons.
; build.sh moves his files there and changes the calls: his calls of the engine go through its gates (far_...), and the engine's
; step and the main program's frame call his three steps here with jsl. 14 cycles more for each of the three in a frame.
; In, Out, Changes: as the near routine of the same name (src/names.inc). D = 0, DB = 0.
.p816
.export qfar_step_player : far, qfar_step_player_walls : far, qfar_step_view : far
.import step_player, step_player_walls, step_view
.segment "QUOTE"
qfar_step_player:
	jsr step_player
	rtl
qfar_step_player_walls:
	jsr step_player_walls
	rtl
qfar_step_view:
	jsr step_view
	rtl
