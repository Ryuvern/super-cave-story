; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 299
; NAME intro_kings
; BANK 3
; BETWEEN y=kings_rest_y
; The two in their bubbles in the opening (type 299, room 72): they float up and down by turns, 50 steps each way, the left one half a way ahead. The
; original's 0x4623D0.
; e_timer = all steps; e_timer2 = steps until it turns, less 1. Both are looked up only when it turns. States: 0 new, 1 it floats.
; Its speed is the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "kings_way", 2			; its speed now
OWN "kings_rest_y", 2
KINGS_FLOAT	= POS($40)
KINGS_TURN	= TIME(50)
KINGS_ROUND	= 600 * KINGS_TURN	; 10 minutes, a whole number of ways to and fro: the opening may stand for so long, and 50 steps later
					; `divide` has no more room
	ROUTINE intro_kings
	BETWEEN_BEGINS , e_kings_rest_y
	lda e_state
	bne @floats
	inc e_state
	stz e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
	stz e_timer
	lda e_dir
	cmp #DIR_LEFT
	bne @floats
	lda #KINGS_TURN / 2
	sta e_timer
	lda e_y
	sec
	sbc #POS($640)
	sta e_y
	bcs @floats
	dec e_y + 2
@floats:
	inc e_timer
	dec e_timer2
	bmi @turns
	jmp @moves

; The way it goes now, and for how long: from the number of ways of 50 steps that are over
@turns:	lda e_timer
	cmp #KINGS_ROUND
	bne :+
	lda #0
	sta e_timer
:	ldx #KINGS_TURN
	jsr divide
	lsr a				; each second time it goes down
	lda #KINGS_FLOAT
	bcs :+
	lda #.loword(-KINGS_FLOAT)
:	sta e_kings_way
	sty e_timer2
	lda #KINGS_TURN - 1
	sec
	sbc e_timer2
	sta e_timer2
@moves:	lda e_kings_way
	MOVE_BY_A e_y
	BETWEEN_PART
	SHOWN e_y, e_kings_way, e_kings_rest_y
	NEXT_OBJECT
