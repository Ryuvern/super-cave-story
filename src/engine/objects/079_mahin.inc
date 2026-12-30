; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 79
; NAME mahin
; BANK 1
; Mahin, a Mimiga (type 79): he shows his back until a script makes him turn round; then he blinks and looks at Quote. In Mimiga Village and in
; Jail No. 1. The original's 0x436870.
; States: 0 new, 1 his back, 2 talking, 3 eyes shut. e_timer = steps with his eyes shut.
.include "shared_people.inc"
MAHIN_FALL	= ACCEL($40)
MAHIN_FASTEST	= SPEED($5FF)
MAHIN_SHUT	= TIME(8)

	ROUTINE mahin
	lda e_state
	dec a
	bne @turned
@rests:	IF_RESTS @to_fall
	NEXT_OBJECT
@to_fall:
	jmp @falls
@shuts:	EYES_SHUT 3
	bra @looks
@turned:
	dec a
	beq @talks
	jmp @other
@talks:	SHOWS_PICTURE 0
	unless_tick @looks
	CHANCE 120, 10, @shuts
@looks:	WITHIN e_x, p_x, POS($4000), @far
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, POS($2000), POS($4000), @far
	FACE_PLAYER
@far:	jmp @rests
@falls:	FALL_AND_HOLD MAHIN_FALL, MAHIN_FASTEST
	NEXT_OBJECT
@other:	bpl @shut
	lda e_state
	bne @on				; no state of its own
	inc e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	jmp @rests
@shut:	dec a
	bne @on				; no state of its own
	EYES_OPEN 2, MAHIN_SHUT, @on
@on:	jmp @rests
