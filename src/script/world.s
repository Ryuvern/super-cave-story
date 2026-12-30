; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Commands that ask something from the rest of the game: objects, Quote, rooms, camera, sound, other screens.
; They read their numbers, turn the scripts' directions into those of the compiled objects, and call an entry of script.inc.
.include "script.inc"
.include "command.inc"
.import script_next, script_command, script_over, script_busy, script_breaks, script_enters, op_jump, turn_kept
.export op_anp, op_boa, op_bsl, op_cmp, op_cmu, op_cnp, op_cps, op_dna, op_dnp, op_fla, op_fmu, op_fob, op_fom, op_fon
.export op_hmc, op_li_add, op_mm0, op_mnp, op_mov, op_myb, op_myd, op_ncj, op_qua, op_rmu, op_smc, op_smp, op_sou, op_sss, op_sps, op_uni
.export op_cil, op_cre, op_esc, op_ini, op_ldp, op_mlp, op_sil, op_slp, op_stc, op_svp, op_tra, op_xx1

; The endless sounds, LOOP_... in src/sound/own/sound.inc
NOISE_NONE	= 0
NOISE_RIVER	= 1
NOISE_CORE	= 2
NOISE_PROPELLER	= 3
PITCH_RIVER	= 400			; <SSS0400; all others are the core

; A new game (0x41D550)
NEW_ROOM	= 13
NEW_EVENT	= 200
NEW_COLUMN	= 10
NEW_ROW		= 8

.segment "SCRIPT"
.a16
.i16

; ---------------------------------------------------------------- objects

directions:	.word DIR_LEFT, DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_FACE, DIR_KEEP
SETTING		= 6			; from here on the number is not a direction
; For <MYD, whose numbers below 10 are all directions: the original stores them as they are, and what is not left shows right
looks:		.word DIR_LEFT, DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_RIGHT, DIR_RIGHT, DIR_RIGHT, DIR_RIGHT, DIR_RIGHT, DIR_RIGHT

; DIRECTION at: Out: A = direction for the entries, script_dirparam. Changes X. Keeps Y.
.macro DIRECTION at
	.local setting, done
	NUMBER at
	sta script_dirparam
	cmp #SETTING
	bcs setting
	asl
	tax
	lda f:directions,x
	bra done
setting:
	lda #DIR_RIGHT
done:
.endmacro

; EVENT_COMMAND entry: event, a number, direction
.macro EVENT_COMMAND entry, bytes
	DIRECTION 5
	pha
	ADVANCE bytes
	NUMBER 3
	pha
	lda f:DATA_SCRIPTS + 1,x
	plx
	ply
	jsl entry
	NEXT
.endmacro
op_anp:	EVENT_COMMAND obj_state, OPSIZE_ANP
op_cnp:	EVENT_COMMAND obj_change, OPSIZE_CNP

op_mnp:	; event, column, row, direction
	BYTE_NUMBER 6
	sta script_dirparam
	.assert OPSIZE_MNP = 7, error	; column a word, row and direction a byte each
	cmp #SETTING
	bcc :+
	lda #DIR_RIGHT			; no direction: as <ANP
	bra :++
:
	asl
	tax
	lda f:directions,x
:
	sta script_direction
	ADVANCE OPSIZE_MNP
	BYTE_NUMBER 5
	tay
	lda f:DATA_SCRIPTS + 3,x
	pha
	lda f:DATA_SCRIPTS + 1,x
	plx
	jsl obj_move
	NEXT

; ONE_NUMBER entry, bytes: a command with one word, which goes to the entry as it is. ONE_BYTE: with one byte. NO_NUMBER: with none.
.macro ONE_NUMBER entry, bytes
	ADVANCE bytes
	NUMBER 1
	jsl entry
	NEXT
.endmacro
.macro ONE_BYTE entry, bytes
	ADVANCE bytes
	BYTE_NUMBER 1
	jsl entry
	NEXT
.endmacro
.macro NO_NUMBER entry
	INY_AT
	jsl entry
	NEXT
.endmacro
op_dnp:	ONE_NUMBER obj_delete, OPSIZE_DNP
op_dna:	ONE_NUMBER obj_delete_type, OPSIZE_DNA
op_boa:	ONE_NUMBER obj_boss_state, OPSIZE_BOA
op_bsl:	ONE_NUMBER obj_boss_bar, OPSIZE_BSL

op_ncj:	; type, event
	NUMBER 1
	phy
	jsl obj_type_lives
	ply
	bcs :+
	NEXT_BY OPSIZE_NCJ
:
	NUMBER 3
	jmp op_jump

; ---------------------------------------------------------------- Quote

op_myd:	; a direction, or from 10 on the event of an object. The original keeps only the lowest byte of the event: <MYD0400 looks for
	; 144, finds nothing and does nothing (0x416B70)
	ADVANCE OPSIZE_MYD
	BYTE_NUMBER 1
	cmp #10
	bcs :+
	asl
	tax
	lda f:looks,x
	jsl player_look
	NEXT
:
	jsl player_look_at
	NEXT

op_myb:	; 0: thrown back while he looks left, 2: right, others: away from the object with that event
	ADVANCE OPSIZE_MYB
	NUMBER 1
	beq @left
	cmp #2
	beq @right
	jsl player_push_from
	NEXT
@left:
	lda #DIR_LEFT
	bra :+
@right:
	lda #DIR_RIGHT
:
	jsl player_push
	NEXT

op_mm0:	NO_NUMBER player_stop
op_hmc:	NO_NUMBER player_hide
op_smc:	NO_NUMBER player_show
op_uni:	ONE_BYTE player_unit, OPSIZE_UNI
op_li_add: ONE_NUMBER player_heal, OPSIZE_LI_ADD

; COLUMN_ROW: Out: A = column, a word, X = row, a byte. For a command that begins with the two. Changes nothing else but A and X.
.macro COLUMN_ROW
	BYTE_NUMBER 3
	pha
	lda f:DATA_SCRIPTS + 1,x
	plx
.endmacro
op_mov:
	ADVANCE OPSIZE_MOV
	COLUMN_ROW
	jsl player_place
	NEXT

; ---------------------------------------------------------------- blocks, camera, screen

op_cmp:	; column, row, block
	ADVANCE OPSIZE_CMP
	BYTE_NUMBER 4
	pha
	COLUMN_ROW
	ply
	jsl room_set_block
	NEXT
op_smp:
	ADVANCE OPSIZE_SMP
	COLUMN_ROW
	jsl room_dec_block
	NEXT

op_fom:	ONE_NUMBER camera_on_player, OPSIZE_FOM
op_fon:	; event, divisor
	ADVANCE OPSIZE_FON
	NUMBER 3
	pha
	lda f:DATA_SCRIPTS + 1,x
	plx
	jsl camera_on_object
	NEXT
op_fob:	; part, divisor
	ADVANCE OPSIZE_FOB
	NUMBER 2
	pha
	lda f:DATA_SCRIPTS + 1,x
	and #$00FF
	plx
	jsl camera_on_boss
	NEXT
op_qua:	ONE_NUMBER camera_quake, OPSIZE_QUA
op_fla:	NO_NUMBER screen_flash

; ---------------------------------------------------------------- sound

op_sou:	ONE_BYTE fsound_effect, OPSIZE_SOU
op_cmu:	ONE_BYTE room_song, OPSIZE_CMU
op_rmu:	NO_NUMBER fsound_music_back
op_fmu:	NO_NUMBER fsound_music_fade
op_sss:	; its number is a pitch, which has two values in the game
	ADVANCE OPSIZE_SSS
	NUMBER 1
	cmp #PITCH_RIVER
	bne :+
	lda #NOISE_RIVER
	bra noise
:
	lda #NOISE_CORE
	bra noise
op_sps:
	INY_AT
	lda #NOISE_PROPELLER
	bra noise
op_cps:	; and <CSS
	INY_AT
	lda #NOISE_NONE
; noise: In: A = NOISE_*
noise:
	jsl fsound_loop
	NEXT

; ---------------------------------------------------------------- rooms

op_tra:	; room, event, column, row. The new room's script goes on in this turn, or as soon as the room is there
	phy
	BYTE_NUMBER 1
	jsl script_room
	ply
	phy
	NUMBER 2
	jsl script_start_event
	ply
	BYTE_NUMBER 6
	tay
	lda f:DATA_SCRIPTS + 4,x
	pha
	lda f:DATA_SCRIPTS + 1,x
	and #$00FF
	plx
; enter: In: A = room, X, Y = column, row; the script's next event has begun
enter:	; the turn goes on in the new room, with the clock that the start of its event has set
	pha
	lda #TURN_STEPS
	sta turn_kept
	pla
	jsl room_enter
	bcc busy
	NEXT
busy:
	jmp script_enters

op_ini:	; a new game. The original goes on four letters behind the start of the first script, which begins with <KEY
	jsl new_game
	inc script_at
	bra enter_first
op_ldp:	; to look for the saved game takes 28 % of a frame, and to load it 84 %: both in one step would make that frame late. The turn ends here, and the command stays the next one
	lda script_dirparam
	cmp #GAME_FOUND
	beq :+
	jsl game_saved
	bcc @new
	lda #GAME_FOUND
	sta script_dirparam
	lda #TURN_STEPS - 1		; the next turn is in the next step
	sta turn_clock
	rtl
@new:	jsl new_game
enter_first:
	lda #NEW_ROOM
	ldx #NEW_COLUMN
	ldy #NEW_ROW
	bra enter
:
	lda #0				; the original starts event 0 in the saved room: nothing
	jsl script_start_event
	jsl game_load
	bcc busy
	NEXT

; new_game: far. Everything of a new game but the room itself: its event 200 is ready, and room_enter has to follow. Changes everything that a saved game has
new_game:
	jsl player_new
	jsl script_new_game
	jsl begin_game			; noise, boss, camera, stars, playing time; dark, until the first script fades in
	lda #NEW_ROOM
	jsl script_room
	lda #NEW_EVENT
	jml script_start_event

; ---------------------------------------------------------------- other screens

; SCREEN_NEXT: the script goes on in this turn, unless the entry says that it is not finished.
.macro SCREEN_NEXT entry
	jsl entry
	bcs :+
	jmp script_breaks
:
	NEXT
.endmacro
op_svp:
	INY_AT
	SCREEN_NEXT game_save
op_stc:
	INY_AT
	SCREEN_NEXT counter_stop
op_cre:
	INY_AT
	lda game_flags
	ora #GAME_CREDITS
	sta game_flags
	SCREEN_NEXT credits_start
; <SIL, <CIL. picture: In: A = its number, 0 = none
op_sil:
	ADVANCE OPSIZE_SIL
	BYTE_NUMBER 1
picture:
	SCREEN_NEXT credits_picture
op_cil:
	INY_AT
	lda #0
	bra picture

op_mlp:	; the screens with a loop of their own end the turn
	INY_AT
	jsl screen_map
	bcs :+
	jmp script_busy
:
	rtl
op_xx1:
	ADVANCE OPSIZE_XX1
	BYTE_NUMBER 1
	jsl screen_island
	bcs :+
	jmp script_busy
:
	rtl
op_slp:
	INY_AT
	lda game_flags
	and #.loword(~(GAME_MOVES | GAME_CONTROL))
	sta game_flags
	lda #1
	sta hud_locked
	jsl screen_teleporter
	bcs :+
	jmp script_busy
:	; finished at once: then no step of a screen stands behind it either
	jsl script_answer
	lda #.loword(-1)
	sta turn_kept
	rtl

op_esc:
	INY_AT
	jsl script_over
	jsl game_title
	rtl
