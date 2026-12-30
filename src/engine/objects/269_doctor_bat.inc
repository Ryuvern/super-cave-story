; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 269
; NAME doctor_bat
; BANK 4
; The Doctor's bat (type 269): his second form (267) throws dozens of them. It flies straight on and turns round at walls, floor and ceiling,
; one side in a step, in a corner sideways first. The original's 0x45BCB0.
; It flies by a copy of the speed that its maker gave it, as the original's does. e_animtimer = steps until the next picture, less 1: it counts down.
; States: 0 its first step, 1 flies.
DOCTOR_BAT_PICTURE	= TIME(2)
OWN_FIELDS
OWN "bat_across", 2
OWN "bat_down", 2

	ROUTINE doctor_bat
	lda e_touch
	bne @touches
@moves:	lda e_bat_across
	beq @still
	bmi @left
	clc
	adc e_x
	sta e_x
	bcc @x_done
	inc e_x + 2
	bra @x_done
@left:	clc
	adc e_x
	sta e_x
	bcs @x_done
	dec e_x + 2
@x_done:
	lda e_bat_down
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
	dec e_animtimer
	bmi @picture
@end:	NEXT_OBJECT

@still:	; No speed across: perhaps it is new
	lda e_state
	bne @x_done
@first:	inc e_state
	lda e_xspeed
	sta e_bat_across
	lda e_yspeed
	sta e_bat_down
	lda #DOCTOR_BAT_PICTURE
	sta e_animtimer
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_touch
	beq @moves
@touches:
	ldx e_state
	beq @first
	ldx e_bat_across
	beq @upright
	bmi @to_left
	bit #TOUCH_RIGHT
	beq @upright
	lda #DIR_LEFT
	bra @turns
@to_left:
	bit #TOUCH_LEFT
	beq @upright
	lda #DIR_RIGHT
@turns:	sta e_dir
	PICTURE_CHANGED
	lda #0
	sec
	sbc e_bat_across
	sta e_bat_across
	jmp @moves
@upright:
	ldx e_bat_down
	bmi @to_top
	and #TOUCH_FLOOR
	bra @walls
@to_top:
	and #TOUCH_UP
@walls:	beq :+
	lda #0
	sec
	sbc e_bat_down
	sta e_bat_down
:	jmp @moves

@picture:
	lda #DOCTOR_BAT_PICTURE
	sta e_animtimer
	lda e_frame			; three pictures
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
