; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 352
; NAME the_cast
; BANK 3
; SPRITES 138 137 143 136 320 144 133 294 293 408 130 131 498 250
; A figure of the credits' last picture (type 352): it falls from above and stands. The script says who it is: 100 times its number as direction.
; The original's 0x46D5D0. States: 0 new, 1 falls, 2 stands. King gets his sword (145), which is told by e_timer2 that it has to be on his other side.
OWN_FIELDS
OWN "cast_who", 2			; 0 to 13: King, Toroko, Kazuma, Sue, Momorin, Booster, Jenka, the nurse, Gero, Balrog, Curly, Misery, Malco, the gunsmith
CAST_FALL	= ACCEL($40)
CAST_FASTEST	= SPEED($5FF)
CAST_BALROG	= 9
CAST_MISERY	= 11

	ROUTINE the_cast
	lda e_state
	beq @first
	dec a
	bne @stands
@falls:	bit e_touch
	bmi @lands			; TOUCH_FLOOR
	lda e_yspeed
	clc
	adc #CAST_FALL
	cmp #CAST_FASTEST + 1
	bmi :+
	lda #CAST_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
@stands:
	NEXT_OBJECT
; It is on the floor, and shows its standing picture
@lands:	stz e_yspeed
	inc e_state
	stz e_frame
	lda e_cast_who
	cmp #CAST_MISERY
	bne :+
	lda #2
	sta e_frame
:	PICTURE_CHANGED
	HOLD 0
	NEXT_OBJECT

; State 0: who it is, and with that its sprite, its picture and its side
@first:	inc e_state
	HOLD HOLD_DOWN
	lda e_dir
	ldx #0
	cmp #4				; the original's 0 to 2 are 1, 2, 0 here: King's number
	bcc :+
	ldx #100
	jsr divide
	tax
:	stx e_cast_who
	txa
	asl a
	asl a
	asl a
	tax
	lda f:@figures + 4,x
	sta e_dir
	lda f:@figures + 2,x
	sta e_frame
	lda f:@figures,x
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	PICTURE_CHANGED
	lda e_cast_who
	beq @king
	cmp #CAST_BALROG
	bne @known
	lda e_x
	sec
	sbc #PIXEL
	sta e_x
	bcs @known
	dec e_x + 2
@known:	jmp @falls
; King's sword
@king:	inc e_timer2
	stz new_x			; it finds its place by itself
	stz new_x + 2
	stz new_y
	stz new_y + 2
	NEW_PLAIN
	stz new_dir			; DIR_RIGHT
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_KINGS_SWORD
	jmp @falls
; the sprite, the picture while it falls, the side; standing it is picture 0, Misery's 2
@figures:
	.word 138, 6, DIR_RIGHT, 0
	.word 137, 2, DIR_RIGHT, 0
	.word 143, 4, DIR_RIGHT, 0
	.word 136, 4, DIR_RIGHT, 0
	.word 320, 2, DIR_LEFT, 0
	.word 144, 8, DIR_LEFT, 0
	.word 133, 0, DIR_LEFT, 0
	.word 294, 1, DIR_RIGHT, 0
	.word 293, 1, DIR_RIGHT, 0
	.word 408, 1, DIR_RIGHT, 0
	.word 130, 3, DIR_RIGHT, 0
	.word 131, 0, DIR_LEFT, 0
	.word 498, 1, DIR_LEFT, 0
	.word 250, 1, DIR_LEFT, 0
