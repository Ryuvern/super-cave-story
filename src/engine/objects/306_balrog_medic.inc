; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 306
; NAME balrog_medic
; BANK 1
; Balrog as a nurse in the clinic of the ending (type 306, room 74): he stands, and now and then his eyes are shut. The original's 0x462F60. Nothing moves
; him.
; States: 0 new, 1 stands, 2 his eyes are shut. e_timer = steps with shut eyes.
.include "shared_chance.inc"
.include "shared_moves.inc"
MEDIC_BLINKS	= TIME(8)
MEDIC_SINKS	= POS($800)

	ROUTINE balrog_medic
	UNLESS_TICK_FAR @first		; all that he does counts, but his first step
	lda e_state
	dec a
	bne @other
@stands:
	RANDOM_IS 121, 10, @shuts
@end:	NEXT_OBJECT
@shuts:	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	inc a
	sta e_state
	NEXT_OBJECT

@other:	bmi @begins
	dec a
	bne @end
	lda e_timer
	inc a
	sta e_timer
	cmp #MEDIC_BLINKS + 1
	bcc @end
	stz e_frame
	PICTURE_CHANGED
	dec e_state
	NEXT_OBJECT

.if STEPS <> 50
@first:	lda e_state
	bne @end
.endif
@begins:
	inc e_state
	stz e_animtimer
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	lda e_y
	clc
	adc #MEDIC_SINKS
	sta e_y
	bcc :+
	inc e_y + 2
:	unless_tick @end
	jmp @stands
