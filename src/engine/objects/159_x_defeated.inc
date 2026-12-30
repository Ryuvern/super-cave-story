; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 159
; NAME x_defeated
; BANK 6
; BETWEEN x=cat_rest_x y=cat_rest_y
; The cat that is left of Monster X (type 159): it trembles for a second, then falls out of the picture to the left. The original's 0x4474C0. Its
; maker is Monster X's last step. It has one picture, whatever its direction is, and shows the one to the right.
; States: 0 new, 1 trembles, 2 falls. e_timer = steps since it is there.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
.include "shared_long.inc"
OWN_FIELDS
OWN "cat_rest_x", 2
OWN "cat_rest_y", 2
CAT_TREMBLES	= TIME(50)
CAT_LEFT	= POS($100)
CAT_FALL	= POS($40)
CAT_GONE	= POS($50000)		; below this y it is gone
CAT_CLOUDS	= 8
CAT_CLOUD_SPEED	= SPEED($155)
CAT_BESIDE	= 16			; a cloud's place: up to so many pixels beside it

	ROUTINE x_defeated
	BETWEEN_BEGINS e_cat_rest_x, e_cat_rest_y
	lda e_state
	dec a
	beq @trembles
	bmi :+
	jmp @falls
:	jmp @first
@trembles:
	lda e_timer
	inc a
	sta e_timer
	cmp #CAT_TREMBLES + 1
	jcs @begins
	and #2				; two steps to the right, two to the left
	beq @back
	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc @smokes
	inc e_x + 2
	bra @smokes
@back:	lda e_x
	sec
	sbc #PIXEL
	sta e_x
	bcs @smokes
	dec e_x + 2
@smokes:
	lda e_timer
	and #7
	cmp #1
	bne @end
	lda #1
	jsr @clouds
@end:	BETWEEN_ENDS e_cat_rest_x, e_cat_rest_y

@begins:				; step 51: bit 1 is set, so one more pixel to the right, and it is off
	inc e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-CAT_LEFT)
	sta e_xspeed
	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc :+
	inc e_x + 2
:	MOVE_X
	jmp @end

@falls:	lda e_yspeed
	clc
	adc #CAT_FALL
	sta e_yspeed
	lda #.loword(CAT_GONE)		; y > the end?
	cmp e_y
	lda #.hiword(CAT_GONE)
	sbc e_y + 2
	bmi @gone
@on:	MOVE_X
	MOVE_Y
	inc e_timer
	jmp @smokes
@gone:	GONE
	bra @on

@first:	inc e_state
	stz e_dir
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
	lda #CAT_CLOUDS
	jsr @clouds
	jmp @trembles

; @clouds: clouds of smoke around it. Their speed is drawn as the original does, though they draw another in their first step.
; In:      A = how many.
; Changes: A, X, Y, t_*, new_*, o_1.
@clouds:
	sta o_1
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
@one:	ldx #.loword(-CAT_CLOUD_SPEED)
	ldy #CAT_CLOUD_SPEED
	jsr random_between
	sta new_yspeed
	ldx #.loword(-CAT_CLOUD_SPEED)
	ldy #CAT_CLOUD_SPEED
	jsr random_between
	sta new_xspeed
	jsr @beside
	clc
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	jsr @beside
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	MAKE TYPE_CLOUD
	dec o_1
	bne @one
	rts
; @beside: X:A = random(-16, 16) pixels, as a distance. Changes A, X, Y, t_1, t_2, t_3
@beside:
	ldx #.loword(-CAT_BESIDE)
	ldy #CAT_BESIDE
	jsr random_between
	ldx #0
	xba
	and #$FF00
	asl a
	bcc :+
	dex
:	rts
