; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 244
; NAME lava_drip
; BANK 2
; SPRITES 346
; Drip of lava (type 244, made by 245): it falls and splashes where it touches something. The original's 0x455AB0. It has no states: its picture 0
; says that it is new.
LAVA_DRIP_FALL	= ACCEL($40)
LAVA_DRIP_FASTEST = SPEED($5FF)
LAVA_DRIP_HEARD_X = POS(256 * PIXEL)
LAVA_DRIP_HEARD_Y = POS(160 * PIXEL)

	ROUTINE lava_drip
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP
	bne @splashes
	lda e_frame
	beq @first
@falls:	lda e_yspeed
	clc
	adc #LAVA_DRIP_FALL
	cmp #LAVA_DRIP_FASTEST + 1
	bmi :+
	lda #LAVA_DRIP_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	NEXT_OBJECT
@first:	lda #4				; its picture in the sheet of the drop that grows
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
	bra @falls

@splashes:
	NEW_BESIDE 0, POS(4 * PIXEL)
	lda #3
	sta o_1
@splash:
	EFFECT EFFECT_SPARK, 2
	dec o_1
	bne @splash
; It is heard only when Quote is near
	WITHIN e_x, p_x, LAVA_DRIP_HEARD_X, @gone
	WITHIN e_y, p_y, LAVA_DRIP_HEARD_Y, @gone
	SOUND SOUND_BUBBLING
@gone:	OBJECT_ENDS
