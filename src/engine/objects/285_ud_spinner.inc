; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 285
; NAME ud_spinner
; BANK 6
; One of a pair of shots of the Undead Core (type 285, made by src/bosses/7_undead_core.inc). The two circle around one middle,
; 4 pixels across and 6 down; the middle flies faster and faster to its side, and each leaves a trail (286) in each step that counts. The second of the
; pair comes with $400 in its direction: half a turn. e_xmark, e_ymark = the middle, e_xspeed = its speed. The original's 0x460910; the 128 steps that it
; counts there nobody reads.
; States: 0 new, 1 it circles.
OWN_FIELDS
OWN "spinner_angle", 2			; where on the circle, of 256
.if STEPS = 50
SPINNER_TURNS	= 24
SPINNER_PULL	= $15
.else
SPINNER_TURNS	= 20			; in each frame
SPINNER_PULL	= 14			; and 1 more in 9 of 16 frames: 25/36 of $15 is 14.58
.endif

	ROUTINE ud_spinner
	lda map_width			; out of the room at a side: gone
	xba
	lsr a
	lsr a
	lsr a
	cmp e_x + 1
	bcs :+
	jmp @out
:	lda e_state
	bne @circles
	jmp @first
@circles:
	lda e_spinner_angle
	clc
	adc #SPINNER_TURNS
	and #$00FF
	sta e_spinner_angle
	ldx e_dir
	dex				; 1 is left, all else right
	bne @to_right
	.if STEPS = 50
	sec
	.else
	and #63				; 16 numbers in turn
	cmp #36				; clear for 9 of them
	.endif
	lda e_xspeed
	sbc #SPINNER_PULL
@moves:	sta e_xspeed
	MOVE_BY_A e_xmark
	lda e_spinner_angle
	asl a
	tax
	adc #128			; the carry is clear. Y = a quarter of a turn further: the cosine
	and #$01FE
	tay
	lda f:sine,x
	asl a				; * 6: the carry is the sign
	sta w_1
	asl a
	clc
	adc w_1
	bmi @above
	clc
	adc e_ymark
	sta e_y
	lda e_ymark + 2
	adc #0
	bra @across
@out:	OBJECT_VANISHES
@to_right:
	jmp @right
; State 0: its place is the middle; and which one of the two it is, and which way it flies, from the number in its direction
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	stz e_spinner_angle
	lda e_dir
	cmp #$0400
	bcc @circle_begins
	eor #$0402			; the original's 0 is left, 2 right
	lsr a
	sta e_dir
	lda #128
	sta e_spinner_angle
@circle_begins:
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @circles
; The sine is less than 0: it is above the middle
@above:	clc
	adc e_ymark
	sta e_y
	lda e_ymark + 2
	adc #$FFFF
@across:
	sta e_y + 2
	tyx
	lda f:sine,x			; * 4
	asl a
	asl a
	bcs @beside
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	bra @trail
; The middle flies to the right
@right:	.if STEPS = 50
	clc
	.else
	and #63
	cmp #64 - 36			; set for 9 of them
	.endif
	lda e_xspeed
	adc #SPINNER_PULL
	jmp @moves
; The cosine is less than 0: it is left of the middle
@beside:
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #$FFFF
@trail:	sta e_x + 2
	unless_tick @end
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_UD_SPINNER_TRAIL
@end:	NEXT_OBJECT
