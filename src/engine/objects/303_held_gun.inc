; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 303
; NAME held_gun
; BANK 1
; SPRITES 0 494
; 303 (NXEngine has no name for it): the machine gun of Curly (181), but only held: it never shoots or points up. Nothing in the game makes it.
; The original's 0x462AF0. It has no states. e_parent = who holds it.
; The original has this type, so it has a routine here too.
; Its own fields: e_own_4 = sprite

L_nothing__303 = ENGINE_LOCALS_END + 0
; L_nothing__303 + 0 = the handle of who holds it
	ROUTINE held_gun
	lda e_yspeed
	bne @s1
	lda e_parent
	beq @b8
@b7:
	sta L_nothing__303 + 0
	lda #494
	cmp e_own_4
	bne @b10
	lda e_frame
	bne @b13
@b14:
	ldx L_nothing__303 + 0
	lda f:RECORDS + r_dir,x
	cmp #1
	bne @s2
	lda e_dir
	cmp #1
	bne @b18
; Who holds it looks to the left: the gun is 8 pixels left of him
@b19:
	lda f:RECORDS + r_x,x
	clc
	adc #$F000
	sta e_x
	lda f:RECORDS + r_x+2,x
	adc #$FFFF
	sta e_x+2
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y+2,x
	sta e_y+2
	lda f:RECORDS + r_frame,x
	cmp #3
	beq @b28
@b27:
	cmp #5
	beq @b28
@b8:
	NEXT_OBJECT
@s2:
	jmp @b17
@s1:
	bra @b3
@b10:
	sta e_own_4
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	lda e_frame
	beq @b14
@b13:
	stz e_frame
	stz e_pic
	ldx L_nothing__303 + 0
	lda f:RECORDS + r_dir,x
	cmp #1
	bne @b17
	lda e_dir
	cmp #1
	beq @b19
	lda #1
	sta e_dir
	bra @b19
@b18:
	lda #1
	sta e_dir
	stz e_pic
	lda f:RECORDS + r_x,x
	clc
	adc #$F000
	sta e_x
	lda f:RECORDS + r_x+2,x
	adc #$FFFF
	sta e_x+2
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y+2,x
	sta e_y+2
	lda f:RECORDS + r_frame,x
	cmp #3
	bne @b27
; With the holder's pictures 3 and 5 it is a pixel higher
@b28:
	lda e_y
	clc
	adc #$FE00
	sta e_y
	bcs @b8
	dec e_y+2
	NEXT_OBJECT
; It has a speed up or down: first it moves by that
@b3:
	MOVE_Y
	lda e_parent
	beq @holds_nobody
	jmp @b7
@holds_nobody:
	NEXT_OBJECT
@b17:
	lda e_dir
	bne @b23
; To the right: 8 pixels right of him
@b24:
	lda f:RECORDS + r_x,x
	clc
	adc #$1000
	sta e_x
	lda f:RECORDS + r_x+2,x
	adc #0
	sta e_x+2
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y+2,x
	sta e_y+2
	lda f:RECORDS + r_frame,x
	cmp #3
	beq @b28
	jmp @b27
@b23:
	stz e_dir
	stz e_pic
	bra @b24
.assert ENGINE_LOCALS_END + 2 <= $33E0, error, "The variables of this routine"
