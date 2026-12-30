; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 273 277
; NAME droll_shot
; BANK 4
; What a droll of the Plantation (274) and the red demon of the Last Cave (276) throw (types 273 and 277): it flies straight on until it touches
; something, and ends in three clouds. The original's 0x45C5A0 (273) and 0x45D780 (277), the same routine twice. It has no states.
; e_timer = steps it has lived: every fifth sounds.
DROLL_SHOT_EVERY = 5
DROLL_SHOT_FIFTH = $CCCD	; 5 * this = 1 in 16 bits: a number is a multiple of 5 when its product with this is small

	ROUTINE droll_shot
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_UP | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @to_burst
	unless_tick @moves
	lda e_timer
	beq @first
@lives:	inc a
	sta e_timer
	sta FACTOR_1
	lda #DROLL_SHOT_FIFTH
	sta FACTOR_2
	lda e_frame			; three pictures, a new one in each step
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda PRODUCT			; ready by now
	cmp #$FFFF / DROLL_SHOT_EVERY + 1
	bcc @sounds
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT

; Ways that are too long for a branch, and its first step
@to_burst:
	jmp @bursts
@sounds:
	SOUND SOUND_FLYING_BOLT
	bra @moves
@first:	HOLD_BY_SPEED			; it has its speed for good
	lda e_timer
	jmp @lives
@bursts:
	MOVE_X				; it goes on for one step, then the clouds are there
	MOVE_Y
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_CLOUD
	MAKE TYPE_CLOUD
	MAKE TYPE_CLOUD
	OBJECT_VANISHES
