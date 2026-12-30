; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the scripts ask from the game: the commands that save, load, open a screen or end the game. src/script/world.s calls them, each for one command.
; All: far, A16, X16, D = $3000, DB = 0; A, X, Y are lost. Out: carry set = finished at once, the script goes on in the same turn; clear = it waits until
; somebody calls script_go_on or script_answer. An entry that gives the frame away writes main_mode: step_scripts (frame.s) sees that and leaves the step.
.include "main.inc"
.export game_save, game_saved, game_load, game_title, screen_map, screen_teleporter, screen_island, counter_stop, credits_start, credits_picture

.segment "GAMECODE"
.a16
.i16

; <SVP	straight into the place of the game in play. The list only without one, or when the player wants another. The step that the script is in is not over: it
; goes on when the game is written, in the same step of the clock, as if no time had gone by
game_save:
	jsl menu_save_own
	bcc @list
	jsl clock_noted
	lda #MODE_SAVES
	sta main_mode
	clc
	rtl
@list:
	jsl menu_save_open
	lda #WAITS_SAVED
	bra by_script

; <MLP
; The map of the room, with the place where he stands. host_answer ends the wait. Out: carry clear. Changes main_mode, main_waits, host_quote_x, host_quote_y
screen_map:
	jsl where_is_quote
	jsl menu_map_open
	lda #WAITS_SCRIPT
	bra by_script

; <SLP
; The list of places. The script goes on at the event of the chosen one, at event 0 when there is none. Out: carry clear. Changes main_mode, main_waits
screen_teleporter:
	jsl menu_warp_open
	lda #WAITS_JUMP
	bra by_script

; <XX1	The film of the falling island. In: A = 0 it falls until the end, 1 it comes to rest. Out: carry clear. Changes main_mode, main_waits
screen_island:
	jsl menu_island_open
	lda #WAITS_SCRIPT
by_script:	; the screen has this very frame: step_scripts sees the mode and leaves the step. In: A = WAITS_*: who is told when it closes
	sta main_waits
	lda #MODE_SCREEN
	sta main_mode
	clc
	rtl

; <LDP	carry set = there is a saved game. If not, the script begins a new game by itself; that has no time and no stars yet
; A game that was never saved has none, whatever other games there are: the disk's script may have set its flag 431 ("there is a saved game") and the player left the list
game_saved:
	lda files_own
	bmi @none
	lda set_last_slot
	jsl fsave_look
	bcs @there
@none:
	stz play_time
	stz play_time + 2
	lda #$FFFF			; and no place either, whatever stood in the one that cannot be read
	sta files_own
	jsl near_stars
	clc
@there:
	rtl
; <LDP	... and in the next step the game that game_saved has found is read, and its room entered. The frames until the room is there are dark blue. Out: carry
; clear. Changes all that a saved game has, main_after, main_loaded, main_covers, and main_mode, which is MODE_ROOM
game_load:
	jsl menu_load_seen		; host_enter. game_saved has just found the game: a second look at it would make this frame late
	lda #0				; the script goes on behind the loading, so it is not the main program's beginning
	sta main_first
	clc
	rtl

; <ESC	the original goes back to its opening
; The script is over already (op_esc), so nobody asks for the carry. Changes main_mode: the beginning takes this very frame
game_title:
	lda #MODE_RESTART
	sta main_mode
	rtl

; <STC	the time on the counter is kept when it is the shortest so far, and the title shows it. Out: carry set
counter_stop:
	jsl menu_counter_save
	sec
	rtl

; <CRE	the list climbs while the game goes on, so the script goes on, too. The next frame opens it (MODE_OPENS). The interface is told whether
; flag ENDING_FLAG is set. Out: carry set. Changes main_mode
credits_start:
	lda #ENDING_FLAG
	jsl flag_test
	beq :+				; A = 0
	lda #1
:
	jsl menu_credits_open
	lda #MODE_OPENS
	sta main_mode
	sec
	rtl

; <SIL	a big picture slides in beside the list. In: A = its number, 0 = the one that is there slides out (<CIL). Out: carry set
credits_picture:
	jsl menu_credits_picture
	sec
	rtl
