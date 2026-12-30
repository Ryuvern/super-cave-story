; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 145
; NAME kings_sword
; BANK 1
; King's sword (type 145, made by King, 61, and for him in the credits' last picture by 352): he holds it before him, and behind him
; while he leaps (his e_timer2). The original's 0x444620. e_parent = King. He has moved already: he stands before it in the list.
.include "shared_people.inc"
OWN_FIELDS
OWN "sword_held", 2
SWORD_BESIDE	= POS($1400)

	ROUTINE kings_sword
	ldx e_parent
	beq @end
	HOLDS_AS_X e_sword_held
	lda f:RECORDS + r_timer2,x
	beq @before
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	beq @right
	bra @left
@before:
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	bne @right
@left:	lda f:RECORDS + r_x,x
	sec
	sbc #SWORD_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
	sta e_x + 2
	lda #DIR_LEFT
	bra @turns
@right:	lda f:RECORDS + r_x,x
	clc
	adc #SWORD_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	lda #DIR_RIGHT
@turns:	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sta e_y + 2
@end:	NEXT_OBJECT
