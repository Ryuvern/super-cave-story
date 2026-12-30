; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 183
; NAME cai_watershield
; BANK 3
; SPRITES 8
; Bubble around Curly at Quote's side (type 183): seen only while she (180, or 117 after the fight) is in water. It follows her, half of the way in
; each step. The original's 0x44C630. e_parent = Curly.
; States: 0 it goes to her place at once, 1 it follows her.
.include "shared_follow.inc"
OWN_FIELDS
OWN "bubble_held", 2			; HOLDS_AS_MOVED

; State 0. X = Curly, here and in the whole routine
bubble_begins:
	inc e_state
	lda f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sta e_x + 2
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sta e_y + 2
	jmp bubble_there

	ROUTINE cai_watershield
	stz o_5
	ldx e_parent
	jeq bubble_ends
	lda e_state
	beq bubble_begins
	lda f:RECORDS + r_x,x
	sec
	sbc e_x				; 16 bits: the bubble is less than 64 pixels away, see @far
	HALF_WAY e_x, HOLD_ACROSS
	lda f:RECORDS + r_y,x
	sec
	sbc e_y
	HALF_WAY e_y, HOLD_DOWN
; Every second step the other of its two pictures
bubble_there:
	unless_tick @water
	lda e_animtimer			; a picture for two steps
	eor #1
	sta e_animtimer
	bne @water
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda f:RECORDS + r_x + 1,x	; is it? Not often, because nobody puts her elsewhere
	sec
	sbc e_x + 1
	clc
	adc #126
	cmp #2 * 126
	bcs @far
	lda f:RECORDS + r_y + 1,x
	sec
	sbc e_y + 1
	clc
	adc #126
	cmp #2 * 126
	bcc @water
@far:	stz e_state			; to her at once
; Is she in water? Out of it the drawing does not have it
@water:	lda f:RECORDS + r_touch,x
	bit #TOUCH_WATER
	beq @dry
	lda e_behind
	cmp #NOT_DRAWN
	beq @comes
@holds:	HOLDS_AS_MOVED e_bubble_held
	NEXT_OBJECT

@dry:	lda e_behind
	cmp #NOT_DRAWN
	beq bubble_ends
	HIDE
	NEXT_OBJECT
@comes:	SHOW
	stz e_bubble_held
	bra @holds
bubble_ends:
	NEXT_OBJECT
