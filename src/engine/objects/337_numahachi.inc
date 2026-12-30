; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 337
; NAME numahachi
; BANK 7
; SPRITES 452
; Numahachi (type 337): he stands in the Statue Chamber (room 86) and breathes. The original's 0x4696B0. States: 0 and 1 new, 2 stands.
; e_animtimer = steps with this picture.
NUMAHACHI_FALL	= ACCEL($40)
NUMAHACHI_FASTEST = SPEED($5FF)
NUMAHACHI_HIGHER = POS($1000)		; the map holds him 8 pixels too low
NUMAHACHI_BREATHES = TIME(50)

	ROUTINE numahachi
	lda e_state
	cmp #2
	bne @to_first
@breathes:
	unless_tick @falls
	lda e_animtimer			; two pictures, 51 steps each
	inc a
	cmp #NUMAHACHI_BREATHES + 1
	bcc @breath_counted
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@breath_counted:
	sta e_animtimer
@falls:	IF_RESTS @moves
	NEXT_OBJECT
@to_first:
	jmp @first
@moves:	FALL NUMAHACHI_FALL, NUMAHACHI_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT
@to_falls:
	jmp @falls

; Not state 2, and the comparison's flags: carry set for all above it, which are no states of its own
@first:	bcs @to_falls
	dec a
	beq @stands_there
	lda e_y
	sec
	sbc #NUMAHACHI_HIGHER
	sta e_y
	bcs @stands_there
	dec e_y + 2
@stands_there:
	stz e_xspeed
	stz e_frame
	PICTURE_CHANGED
	lda #2
	sta e_state
	jmp @breathes
