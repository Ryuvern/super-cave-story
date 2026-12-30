; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 62 92
; NAME at_computer
; BANK 1
; Kazuma (type 62) and Sue (type 92) at the computer, in Arthur's House and in the Shelter: they type, lean back and sit up by chance.
; The original's 0x4334C0 and 0x439BC0: the same routine twice.
; States: 0 new, 1 typing, 2 leaning back, 3 sitting up; e_timer = steps in 2 or 3.
.include "shared_people.inc"
AT_COMPUTER_LEANS = TIME(40)
AT_COMPUTER_SITS = TIME(80)
AT_COMPUTER_TYPES = TIME(2)

	ROUTINE at_computer
	lda e_state
	dec a
	beq @types
	jmp @other
@idle:	NEXT_OBJECT
@types:	unless_tick @idle
	ANIMATE AT_COMPUTER_TYPES, 0, 1
	CHANCE 80, 1, @leans
@draws:	CHANCE 120, 10, @sits		; both are drawn in each step, and the second one wins
@end:	NEXT_OBJECT
@leans:	EYES_SHUT 2
	jmp @draws
@sits:	lda #3
	sta e_state
	stz e_timer
	dec a
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@other:
	bmi @first
	unless_tick @on
	lda e_state
	cmp #3
	beq @sitting
	bcs @on				; no state of its own
	lda e_timer
	inc a
	sta e_timer
	cmp #AT_COMPUTER_LEANS + 1
	bmi @on
	bra @sits
@sitting:
	lda e_timer
	inc a
	sta e_timer
	cmp #AT_COMPUTER_SITS + 1
	bmi @on
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
@on:	NEXT_OBJECT
@first:	inc e_state			; onto the chair
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	lda e_x
	sec
	sbc #POS($800)
	sta e_x
	bcs :+
	dec e_x + 2
:	lda e_y
	clc
	adc #POS($2000)
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp @types
