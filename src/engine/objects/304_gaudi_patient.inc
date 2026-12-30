; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 304
; NAME gaudi_patient
; BANK 3
; A Gaudi in the clinic of the ending (type 304; four in room 74): he sits (1), lies (10) or writhes in pain (20, 21), as the script says. The original's
; 0x462C80.
; State 0 puts him 10 pixels lower. e_animtimer = steps with this picture. Pictures: 0 sits, 1 lies, 2 and 3 writhes.
.include "shared_people.inc"
PATIENT_WRITHES	= TIME(10)

	ROUTINE gaudi_patient
	lda e_state
	cmp #21
	beq @writhes
	cmp #1
	bne @others
@sits:	SHOWS_PICTURE 0
@end:	NEXT_OBJECT
; State 21: his two pictures of pain take turns
@writhes:
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #PATIENT_WRITHES + 1
	bcs @next
	sta e_animtimer
	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #4
	bcc :+
@pain:	lda #2
:	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@others:
	cmp #10
	beq @lies
	cmp #20
	beq @hurts
	cmp #0
	bne @end
	inc e_state
	lda e_y
	clc
	adc #POS($1400)
	sta e_y
	bcc @sits
	inc e_y + 2
	bra @sits
@lies:	SHOWS_PICTURE 1
	NEXT_OBJECT
; State 20: the first of them
@hurts:	inc e_state
	unless_tick @pain
	lda e_animtimer			; its count goes on from where it was
	inc a
	sta e_animtimer
	cmp #PATIENT_WRITHES + 1
	bcc @pain
	stz e_animtimer
	lda #3
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
