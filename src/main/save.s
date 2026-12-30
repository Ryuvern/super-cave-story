; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A game begins: a new one, a saved one, and the way back into SAVE_IMAGE. The original's routines 0x41D550, 0x41D260, 0x41D040.
; The offsets SAVE_* in SAVE_IMAGE are this game's own, not those of the original's file: tools/data/savegame.py lays the image out,
; and main.inc has a copy of the numbers. The interface writes and reads the image (src/ui/files.s).
; far, A16, X16, D = $3000, DB = 0. All of it runs in the dark or behind the saving screen, so it is written short, not fast.
; A, X, Y are lost everywhere.
.include "main.inc"
.export host_new_game : far, host_enter : far, host_gather : far

.segment "GAMEDP"
main_part:	.res 4
main_by:	.res 2

.segment "GAMECODE"
.a16
.i16

; FROM_IMAGE, TO_IMAGE name, offset, bytes: copies a block between its owner's place and SAVE_IMAGE. The owners' blocks may lie anywhere in cartridge RAM.
.macro FROM_IMAGE name, offset, bytes
	ldx #.loword(SAVE_IMAGE + offset)
	ldy #.loword(name)
	lda #bytes - 1
	mvn #^SAVE_IMAGE, #^name
.endmacro
.macro TO_IMAGE name, offset, bytes
	ldx #.loword(name)
	ldy #.loword(SAVE_IMAGE + offset)
	lda #bytes - 1
	mvn #^name, #^SAVE_IMAGE
.endmacro
.macro ALL_BLOCKS copy
	phb
	copy weapon_type, SAVE_WEAPON_TYPE, 16
	copy weapon_level, SAVE_WEAPON_LEVEL, 16
	copy weapon_xp, SAVE_WEAPON_XP, 16
	copy weapon_max_ammo, SAVE_WEAPON_MAX_AMMO, 16
	copy weapon_ammo, SAVE_WEAPON_AMMO, 16
	copy inventory, SAVE_INVENTORY, 64
	copy teleporter, SAVE_TELEPORTER, 32
	copy seen_maps, SAVE_SEEN_MAPS, 16
	copy story_flags, SAVE_FLAGS, 1000
	plb
.endmacro

; begin_game: what every beginning has in common: no endless sound, no boss, the usual camera, no stars, the time at 0, and dark until a script fades in.
; far, for <INI too (src/script/world.s). The screen is wholly covered behind it. Changes play_time,
; bubble_time, colour_black, hud_boss_max, hud_clock_on, the fade
begin_game:
	stz colour_black			; dark blue behind the rooms; the opening sets it behind this call
	lda #LOOP_NONE
	jsl fsound_loop
	stz hud_boss_max
	stz hud_clock_on		; no saved game has the counter: it comes behind the last place to save
	lda #CAMERA_USUAL
	jsl camera_on_player
	jsl near_stars
	stz play_time
	stz play_time + 2
	lda #0
	sta f:bubble_time
	jml fade_full

fade_is:	; In: A = FADE_*: the screen is so at once, and no script waits for a fade. Changes fade_state, fade_busy, fade_redraw, A. Keeps X, Y
	sta fade_state
	stz fade_busy
	lda #1
	sta fade_redraw
	rtl

; host_new_game: a new game from the title: nothing is left of the
; game before. The screen is dark already, and no menu is open.
; Changes everything that a saved game has, main_after, main_first, main_mode, which is MODE_ROOM
host_new_game:
	jsl player_new
	jsl script_new_game
	jsl begin_game
	lda #MODE_PLAY
	sta main_after
	lda #NEW_ROOM
	jsl script_room
	lda #NEW_EVENT
	jsl first_event
	lda #NEW_ROOM
	ldx #NEW_COLUMN
	ldy #NEW_ROW
	jml enter_room

; host_enter: the game in SAVE_IMAGE, first half: all that the room needs before it is loaded. put_back does the rest.
; In: SAVE_IMAGE from SAVE_STAGE on; it has to stay until put_back has read it. Changes what a saved game holds beside Quote himself (weapons, items, maps, flags,
; hud_weapon, item_selected, jars_more, play_time), what begin_game changes, main_covers, main_after, main_loaded, main_first, and main_mode, which is MODE_ROOM
host_enter:
	jsl player_new
	jsl begin_game
	lda #1				; also for <LDP. Dark blue until the room is there whole
	sta main_covers
	lda #FADE_NONE			; the original shows the room at once
	jsl fade_is
	ALL_BLOCKS FROM_IMAGE
	ldx #14
:	phx				; the sounds of his weapons
	lda f:weapon_type,x
	beq :+
	jsl fsound_weapon
:	plx
	dex
	dex
	bpl :--
	lda f:SAVE_IMAGE + SAVE_WEAPON
	sta hud_weapon
	lda f:SAVE_IMAGE + SAVE_ITEM
	pha
	and #$00FF
	sta item_selected
	pla
	.assert SAVE_JARS_MORE = SAVE_ITEM + 1 && JARS_MOST = 4, error
	xba
	and #JARS_MOST - 1
	sta jars_more
	lda f:SAVE_IMAGE + SAVE_STAGE
	tax
	lda f:SAVE_IMAGE + SAVE_SONG
	jsl song_in_room
	jsr time_in
	lda #MODE_PLAY
	sta main_after
	inc
	sta main_loaded
	lda f:SAVE_IMAGE + SAVE_STAGE
	jsl script_room
	lda #0				; as the original: it is over at once
	jsl first_event
	lda f:SAVE_IMAGE + SAVE_Y + 1	; a block has 8,192 parts
	.repeat 13 - 8
	lsr
	.endrepeat
	tay
	lda f:SAVE_IMAGE + SAVE_X + 1
	.repeat 13 - 8
	lsr
	.endrepeat
	tax
	lda f:SAVE_IMAGE + SAVE_STAGE
	jml enter_room

; put_back: the room is there, and Quote stands on the block. Now himself: exact place, life, what he wears.
; In: SAVE_IMAGE. Called by `room` (modes.s) in the first frame of the room, before its first step.
; Changes main_loaded, Quote's place, direction, life, equipment, stars and way of moving (player_unit), health_shown, the camera, and the display's copy of the weapons
put_back:
	lda #0
	sta main_loaded
	lda f:SAVE_IMAGE + SAVE_EQUIPMENT
	jsl player_equip
	lda f:SAVE_IMAGE + SAVE_MOVEMENT
	jsl player_unit
	lda f:SAVE_IMAGE + SAVE_MAX_HEALTH
	sta p_hp_most
	lda f:SAVE_IMAGE + SAVE_HEALTH
	sta p_hp
	sta health_shown		; of what he lost before he died nothing is left to fall
	ldx #2
:
	lda f:SAVE_IMAGE + SAVE_X,x
	sta p_x,x
	lda f:SAVE_IMAGE + SAVE_Y,x
	sta p_y,x
	dex
	dex
	bpl :-
	ldx #DIR_RIGHT
	lda f:SAVE_IMAGE + SAVE_DIRECTION
	bne :+
	ldx #DIR_LEFT
:
	stx p_dir
	jsl near_stars			; around his new place
	lda f:SAVE_IMAGE + SAVE_WHIMSTARS
	sta f:SHOTS_FAR + p_stars	; in the window it would be the shots' block only as long as nobody else has changed that
	lda #CAMERA_USUAL
	jsl camera_on_player
	jsl camera_place
	jsl weapons_show
	rtl

; host_gather: fills SAVE_IMAGE from SAVE_STAGE on with the game as it is now. Changes nothing of the game.
host_gather:
	lda room_number
	sta f:SAVE_IMAGE + SAVE_STAGE
	lda song_now
	sta f:SAVE_IMAGE + SAVE_SONG
	ldx #2
:
	lda p_x,x
	sta f:SAVE_IMAGE + SAVE_X,x
	lda p_y,x
	sta f:SAVE_IMAGE + SAVE_Y,x
	dex
	dex
	bpl :-
	ldx #2
	lda p_dir
	beq :+
	ldx #0
:
	txa
	sta f:SAVE_IMAGE + SAVE_DIRECTION
	lda p_hp_most
	sta f:SAVE_IMAGE + SAVE_MAX_HEALTH
	lda f:SHOTS_FAR + p_stars
	sta f:SAVE_IMAGE + SAVE_WHIMSTARS
	lda p_hp
	sta f:SAVE_IMAGE + SAVE_HEALTH
	lda hud_weapon
	sta f:SAVE_IMAGE + SAVE_WEAPON
	lda p_equipment
	sta f:SAVE_IMAGE + SAVE_EQUIPMENT
	lda jars_more
	xba
	ora item_selected
	sta f:SAVE_IMAGE + SAVE_ITEM	; and SAVE_JARS_MORE
	lda p_unit
	sta f:SAVE_IMAGE + SAVE_MOVEMENT
	jsr time_out
	ALL_BLOCKS TO_IMAGE
	rtl

; ---------------------------------------------------------------- playing time
; play_time counts frames, a saved game the original's steps of 50. n steps are n + n / 5 frames, and n frames n - n / 6 steps, both rounded
; down: there and back gives the same number again.
; time_in: near. The image's time becomes play_time. time_out: near. play_time goes into the image. Both change A, X, Y, main_part, main_by
time_in:
	lda f:SAVE_IMAGE + SAVE_TIME
	sta play_time
	lda f:SAVE_IMAGE + SAVE_TIME + 2
	sta play_time + 2
	lda #5
	jsr a_part
	tya
	clc
	adc play_time
	sta play_time
	txa
	adc play_time + 2
	sta play_time + 2
	rts
time_out:
	lda #6
	jsr a_part
	sty <main_part
	stx <(main_part + 2)
	lda play_time
	sec
	sbc <main_part
	sta f:SAVE_IMAGE + SAVE_TIME
	lda play_time + 2
	sbc <(main_part + 2)
	sta f:SAVE_IMAGE + SAVE_TIME + 2
	rts

; a_part: play_time / A, rounded down. Out: X, Y = upper, lower half.
; near. In: D = $3000, for main_part and main_by, which it changes. A long division by hand: the number leaves main_part at the top, a bit in each turn, and the
; quotient comes in from below.
a_part:
	sta <main_by
	lda play_time
	sta <main_part
	lda play_time + 2
	sta <(main_part + 2)
	lda #0
	ldx #32
@bit:
	asl <main_part
	rol <(main_part + 2)
	rol
	cmp <main_by
	bcc :+
	sbc <main_by
	inc <main_part
:
	dex
	bne @bit
	ldy <main_part
	ldx <(main_part + 2)
	rts
