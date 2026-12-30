; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 344
; NAME ballos_shut_eye
; BANK 7
; SPRITES 463
; REST off
; A shut eye on the body that covers Ballos (type 344 on 343; the boss's part 0 is its parent), for 100 steps. Direction left: the one on the left of the screen.
; The original's 0x46BE10. As 343 it is made by the build with 50 steps only. It has no states. e_timer = steps that it covers him.
SHUT_EYE_COVERS	= TIME(100)
SHUT_EYE_BESIDE	= POS($3000)
SHUT_EYE_ABOVE	= POS($4800)

	ROUTINE ballos_shut_eye
	unless_tick @there
	lda e_timer
	inc a
	sta e_timer
	cmp #SHUT_EYE_COVERS + 1
	bcs @gone
@there:	ldx e_parent
	lda f:RECORDS + r_y,x
	sec
	sbc #SHUT_EYE_ABOVE
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sbc #0
	sta e_y + 2
	lda e_dir
	dec a
	beq @left
	lda f:RECORDS + r_x,x
	clc
	adc #SHUT_EYE_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	NEXT_OBJECT
@left:	lda f:RECORDS + r_x,x
	sec
	sbc #SHUT_EYE_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
	sta e_x + 2
	NEXT_OBJECT
@gone:	OBJECT_ENDS
