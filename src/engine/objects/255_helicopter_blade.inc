; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 255
; NAME helicopter_blade
; BANK 5
; SPRITES 0 360 361
; One of the two blades of the helicopter (types 255 and 254). To the left: the wide one at the front, to the right: the one at the back. It turns, another
; picture in each step, from the helicopter's state 20 on. The original's 0x457D70.
; States: 0 its first step, 1 waits for the helicopter, 10 and 11 turns. e_parent = the helicopter.
BLADE_TURNS	= 20

; Its place is the helicopter's and this. X = its record. Keeps X. Changes A
.macro BLADE_AT across, down
	lda f:RECORDS + r_x,x
	clc
	adc #.loword(across)
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #.hiword(across)
	sta e_x + 2
	lda f:RECORDS + r_y,x
	clc
	adc #.loword(down)
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #.hiword(down)
	sta e_y + 2
.endmacro

	ROUTINE helicopter_blade
	lda e_state
	cmp #11
	bne @still
; State 11
@turns:	unless_tick @place
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A			; cheaper than to let the drawing find it: it changes in each step
@place:	ldx e_parent
	lda e_dir
	cmp #DIR_LEFT
	beq @front
	BLADE_AT -POS($4000), -POS($6800)
	NEXT_OBJECT
@front:	BLADE_AT POS($2400), -POS($7200)
	NEXT_OBJECT

@still:	cmp #1
	beq @waits
	bcc @first
	cmp #10
	bne @other
	lda #11
	sta e_state
	jmp @turns
@first:	inc e_state
	lda e_dir
	cmp #DIR_LEFT
	bne @back
	SPRITE 360
	bra @waits
@back:	SPRITE 361
@waits:	ldx e_parent
	lda f:RECORDS + r_state,x
	cmp #BLADE_TURNS
	bcc @other
	lda #10
	sta e_state
@other:	jmp @place
