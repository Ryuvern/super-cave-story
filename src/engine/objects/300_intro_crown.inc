; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 300
; NAME intro_crown
; BANK 3
; The Demon Crown in the opening (type 300, room 72): every 8 steps a spark rises from it. The original's 0x4624E0. States: 0 new, 1 it stands.

	ROUTINE intro_crown
	lda e_state
	beq @first
@sparks:
	unless_tick @end
	lda e_animtimer
	inc a
	sta e_animtimer
	and #7
	dec a
	bne @end
	NEW_BESIDE 0, POS($1000)
	lda #17				; random(-8, 8) pixels beside it
	jsr random_below
	sec
	sbc #8
	bpl :+
	dec new_x + 2
:	xba
	and #$FF00
	asl a
	clc
	adc new_x
	sta new_x
	bcc :+
	inc new_x + 2
:	EFFECT EFFECT_BUMP, 1
@end:	NEXT_OBJECT
; State 0: it stands 6 pixels lower than its place in the map
@first:	inc e_state
	lda e_y
	clc
	adc #POS($C00)
	sta e_y
	bcc @sparks
	inc e_y + 2
	bra @sparks
