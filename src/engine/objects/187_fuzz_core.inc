; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 187
; NAME fuzz_core
; BANK 3
; BETWEEN x=core_rest_x y=core_rest_y
; Core of the fuzzes (type 187), an enemy of the Labyrinth (six in room 45): it swings up and down around its place, and five small ones (188)
; circle around it. It begins after a random time, so that several of them do not swing in step. The original's 0x44CDB0. e_ymark = its place.
; States: 0 makes the small ones, 1 waits up to 50 steps, 2 swings. e_fuzz_angle = how far its circle has turned, 256 = once around: the small ones
; read it.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
.include "shared_long.inc"
.include "shared_moves.inc"
.include "shared_fuzz.inc"
OWN_FIELDS
OWN "fuzz_angle", 2			; the same place in 187 and 188
OWN "core_rest_x", 2
OWN "core_rest_y", 2
OWN "core_turn", 2
CORE_PULL	= POS($10)	; from its place it swings between -$300 and $300
CORE_STARTS	= POS($300)
CORE_FASTEST	= POS($355)		; when something has pushed it further away
CORE_WAITS	= TIME(50)
CORE_SMALL	= 5
CORE_APART	= 51			; the small ones on the circle
CORE_ANGLE	= 120
CORE_TURNS	= 4

; State 0: its place, its waiting time and its five small ones
core_first:
	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #CORE_ANGLE
	sta e_fuzz_angle
	lda #CORE_WAITS + 1
	jsr random_below
	sta e_timer
	NEW_PLAIN
	stz new_x			; they go to their places in their first step
	stz new_x + 2
	stz new_y
	stz new_y + 2
	THIS_HANDLE
	stx new_parent
	lda #0
@one:	sta o_1				; the place on the circle is said as the direction; the original's 0 is DIR_LEFT here
	bne :+
	inc a
:	sta new_dir
	MAKE TYPE_FUZZ
	lda o_1
	clc
	adc #CORE_APART
	cmp #CORE_SMALL * CORE_APART
	bcc @one
	bra core_waits
core_begins:				; state 0 and 1
	dec a
	beq core_waits
	jmp core_first
core_waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #CORE_WAITS
	bcc @moves
	stz e_timer
	inc e_state
	HOLD HOLD_DOWN
	lda #CORE_STARTS
	sta e_yspeed
@moves:	lda e_yspeed			; none before it starts, unless a script sent it back here while it swung
	beq :+
	MOVE_Y
:	jmp core_shows

	ROUTINE fuzz_core
; At 60 steps the last step has shown only a part of the turn: the rest of it first
	.if STEPS <> 50
	lda e_core_turn
	beq @angle_right
	stz e_core_turn
	clc
	adc e_fuzz_angle
	and #$00FF
	sta e_fuzz_angle
@angle_right:
	.endif
	FLIES_BEGINS e_core_rest_x, e_core_rest_y
	lda e_state
	cmp #2
	jne core_begins
	.if STEPS <> 50			; its turn is shown between two steps, too: 3, 7, 10, 13, 17, 20
	lda steps_left
	asl a
	tax
	lda f:core_parts,x
	sta e_core_turn
	lda e_fuzz_angle
	sec
	sbc e_core_turn
	.else
	lda e_fuzz_angle
	.endif
	clc
	adc #CORE_TURNS
	and #$00FF
	sta e_fuzz_angle
	FACE_QUOTE DIR_RIGHT
	SWING e_y, e_yspeed, e_ymark, CORE_PULL, CORE_FASTEST, NONE
; Two pictures in turn; the end of each state
core_shows:
	lda e_animtimer
	inc a
	cmp #FUZZ_PICTURE
	bcs core_turns
	sta e_animtimer
	jmp core_finish
core_turns:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
core_finish:
	FLIES_ENDS e_core_rest_x, e_core_rest_y, FREE
	.if STEPS <> 50
core_parts:				; CORE_TURNS * k / 6 for steps_left = 0 to 4: k = 5 to 1
	.word 3, 3, 2, 1, 1
	.endif
