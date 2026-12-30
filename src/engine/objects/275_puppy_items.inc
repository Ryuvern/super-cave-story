; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 275
; NAME puppy_items
; BANK 3
; SPRITES 497
; Puppy of the Plantation (type 275, room 56): it wags its tail when Quote is near, but never turns to him. The original's 0x45CC80. As the puppy 130 but
; for that, for its bits and its distance across.
; States: 0 new, 1 it stands, 2 its eyes are shut. e_timer = steps with shut eyes, e_animtimer = steps with this picture of its tail.
; Its pictures: 0 stands, 1 eyes shut, 2 and 3 wags. 0 and 2 look the same, but another one follows each.
.include "shared_people.inc"		; CHANCE, FALLS_ON
ITEMS_FALL	= ACCEL($40)
ITEMS_FASTEST	= SPEED($5FF)
ITEMS_NEAR	= POS($8000)
ITEMS_ABOVE	= POS($4000)			; so far above it he may be, and so far below
ITEMS_BELOW	= POS($2000)
ITEMS_BLINKS	= TIME(8)
ITEMS_PICTURE	= TIME(3)

	ROUTINE puppy_items
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	unless_tick @looks
	CHANCE 120, 10, @to_blink
@looks:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, ITEMS_BELOW, ITEMS_ABOVE, @falls
	lda e_x + 1
	sec
	sbc p_x + 1
	WITHIN_2 e_x, p_x, ITEMS_NEAR, ITEMS_NEAR, @falls
	jmp @near
; The end of each step: it falls, unless it rests on its floor
@falls:	IF_RESTS @to_fall
	NEXT_OBJECT
@to_fall:
	jmp @fall
@to_blink:
	jmp @blinks
; Not state 1: N is set in state 0
@other:	bpl @shut
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	jmp @stands
@shut:	unless_tick @falls		; state 2
	lda e_timer
	inc a
	sta e_timer
	cmp #ITEMS_BLINKS + 1
	bcc @falls
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	bra @falls
@blinks:
	stz e_timer
	lda #1
	sta e_frame
	inc a
	sta e_state
	PICTURE_CHANGED
	jmp @looks

; He is near: its tail, a new picture every 4 steps
@near:	unless_tick @far
	lda e_animtimer
	inc a
	cmp #ITEMS_PICTURE + 1
	bcs @next
	sta e_animtimer
@far:	jmp @falls
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #4
	bcc :+
	lda #2
:	sta e_frame
	PICTURE_CHANGED
	jmp @falls
@fall:	FALLS_ON ITEMS_FALL, ITEMS_FASTEST
