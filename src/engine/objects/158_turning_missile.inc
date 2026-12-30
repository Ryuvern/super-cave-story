; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 158 301
; NAME misery_missile
; BANK 4
; The missile of Misery (type 301): it flies at 2 pixels a step and turns by 1/256 of a turn towards Quote in each. The original's 0x4625A0.
; Misery (283) says the angle at which it leaves as the direction; it is read once. No wall stops it, only a shot ends it.
; The fish missile of Monster X (type 158, the original's 0x447180) flies by the same rule, with other pictures. Its maker
; (src/bosses/3_monster_x.inc) says which launcher it leaves as the direction, with the original's numbers: 0 up and left, 1 up and right, 2 down
; and right, 3 down and left.
; e_animtimer = steps until the next puff behind it, less 1: it counts down.
MISSILE_PUFFS	= TIME(2)
MISSILE_NEAR	= 32			; so close to a border the lowest bits count, which the quick test leaves out
MISSILE_BACK	= 900			; ... and so far behind it lies the way straight back, for up to 2,000 pixels
OWN_FIELDS
OWN "missile_angle", 2

	ROUTINE misery_missile
	lda e_state
	beq @first
@flies:	lda e_missile_angle
	asl a
	tax
	lda f:missile_ways + 128,x
	sta e_xspeed
	bmi @left
	clc
	adc e_x
	sta e_x
	bcc @x_done
	inc e_x + 2
	bra @x_done
@first:	inc e_state
	lda e_dir
	ldx e_type
	cpx #TYPE_X_MISSILE
	bne @angle
	asl a				; 0 to 3 -> 160, 224, 32, 96: an eighth of a turn beside the quarters
	asl a
	asl a
	asl a
	asl a
	asl a
	clc
	adc #160
	and #$00FF
@angle:	sta e_missile_angle
	stz e_dir			; one row of pictures, whatever its direction is
	asl a
	tax
	lda f:missile_pictures,x	; its first frame may be one that does not count
	sta e_frame
	PICTURE_CHANGED
	lda #MISSILE_PUFFS
	sta e_animtimer
	HOLD HOLD_ACROSS | HOLD_DOWN
	bra @flies
@left:	clc
	adc e_x
	sta e_x
	bcs @x_done
	dec e_x + 2
@x_done:
	lda f:missile_ways,x
	sta e_yspeed
	bmi @up
	clc
	adc e_y
	sta e_y
	bcc @y_done
	inc e_y + 2
	bra @y_done
@up:	clc
	adc e_y
	sta e_y
	bcs @y_done
	dec e_y + 2
@y_done:
	unless_tick @end
	; On which side of its way is he? The way to him in half pixels, times the border of its angle
	lda p_x + 1
	sec
	sbc e_x + 1
	sta o_1
	sta FACTOR_1
	lda f:missile_turn_x,x
	sta FACTOR_2
	lda p_y + 1
	sec
	sbc e_y + 1
	ldy PRODUCT + 1
	sta o_2
	sta FACTOR_1
	lda f:missile_turn_y,x
	sta FACTOR_2
	tya
	clc
	adc #MISSILE_NEAR
	clc
	adc PRODUCT + 1
	cmp #2 * MISSILE_NEAR
	bcc @look
	tay
	bmi @back
@on:	lda e_missile_angle
	inc a
	bra @turned
@end:	NEXT_OBJECT
@back:	cpx #2 * 128			; from half a turn on the way straight back belongs to the other side
	bcs @behind
@less:	lda e_missile_angle
	dec a
@turned:
	and #$00FF
	sta e_missile_angle
	asl a
	tax
	lda f:missile_pictures,x
	cmp e_frame
	beq @same
	sta e_frame
	PICTURE_IS_A
@same:	dec e_animtimer
	bpl @end
	lda #MISSILE_PUFFS
	sta e_animtimer
	NEW_HERE
	EFFECT EFFECT_SMOKE, 4
	NEXT_OBJECT

@behind:
	cmp #.loword(-MISSILE_BACK)
	bcc @less
	lda o_1				; does he lie behind it at all?
	eor e_xspeed
	bmi @look
	lda o_2
	eor e_yspeed
	bpl @less
@look:	; The original's own way: the angle to him against its own
	NEW_HERE
	jsr angle_to_player
	sec
	sbc e_missile_angle
	bcc @smaller
	cmp #128
	bcs @to_less
	jmp @on
@smaller:
	cmp #.loword(-127)
	bcs @to_less
	jmp @on
@to_less: jmp @less
	.if HALF = 0
	.export missile_ways : far, missile_turn_x : far, missile_turn_y : far, missile_pictures : far
	.include "shared_missile_ways.inc"
	.else
	.import missile_ways : far, missile_turn_x : far, missile_turn_y : far, missile_pictures : far
	.endif
