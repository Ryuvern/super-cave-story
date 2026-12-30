; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 355
; NAME balrog_passenger
; BANK 1
; SPRITES 130 3
; Quote and Curly (type 355), carried by Balrog out of the Seal Chamber (12) and through the clouds (356). The original's 0x46E280.
; They act behind Balrog, because they stand behind him in the list, so they are always where he is now. Whoever makes one gives it e_dir (the
; original's direction: who it is) and e_parent. They hang on him at whole pixels and are held as he is (12 only flies up, 356 also to the sides), so
; nothing shakes between them. It has no states.
OWN_FIELDS
OWN "passenger_x", 4			; how far from his middle
OWN "passenger_y", 4
OWN "passenger_on", 2			; his type + 1: when that changes he has flown out of the room

	ROUTINE balrog_passenger
	ldx e_parent
	lda f:RECORDS + r_type,x
	inc a
	cmp e_passenger_on
	bne @first
@rides:	lda f:RECORDS + r_x,x
	clc
	adc e_passenger_x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc e_passenger_x + 2
	sta e_x + 2
	lda f:RECORDS + r_y,x
	clc
	adc e_passenger_y
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc e_passenger_y + 2
	sta e_y + 2
	NEXT_OBJECT

; Its first step: who it is, and where that one hangs. Or Balrog is of another type now: he has flown out of the room
@first:	ldy e_passenger_on
	beq :+
	OBJECT_ENDS			; nobody can see them any more
:	sta e_passenger_on
	lda e_dir
	asl a
	asl a
	asl a
	tax
	lda f:@places,x
	sta e_passenger_x
	bpl :+
	dec e_passenger_x + 2
:	lda f:@places + 2,x
	sta e_passenger_y
	bpl :+
	dec e_passenger_y + 2
:	lda f:@places + 4,x
	sta e_frame
	lda f:@places + 6,x
	sta e_dir			; only for the picture from now on
	lda f:@places + 4,x
	cmp #13
	bcs :+				; Curly's 18
	cmp #7
	beq :+
	SPRITE 3
:	PICTURE_CHANGED
	ldx e_behind			; HOLD
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora #CHAIN_CLOSER | HOLD_DOWN
	ldy e_passenger_on
	cpy #12 + 1
	beq :+
	ora #HOLD_ACROSS
:	sta f:RECORDS + r_draw,x
	ldx e_parent
	jmp @rides
; For e_dir 0 to 3 (the original's direction 2, 0, 1, 3): how far beside and below him, the frame, where he looks. Frames 5 and 12 are Quote's, 7 and 18 Curly's
@places:
	.word .loword(-7 * PIXEL), .loword(-19 * PIXEL), 12, DIR_RIGHT
	.word .loword(-14 * PIXEL), 10 * PIXEL, 5, DIR_RIGHT
	.word 14 * PIXEL, 10 * PIXEL, 7, DIR_LEFT
	.word 4 * PIXEL, .loword(-19 * PIXEL), 18, DIR_DOWN
