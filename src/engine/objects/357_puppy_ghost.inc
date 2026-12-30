; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 357
; NAME puppy_ghost
; BANK 7
; SPRITES 453
; Ghost of a puppy in the Corridor (type 357, room 88): a spark rises from it every 8 steps, and when a script says so (state 10) it flickers and is gone
; after a second.
; The original's 0x46E730. States: 0 it stands, 10 and 11 it goes. e_timer = steps in this state.
GHOST_FLICKERS	= TIME(50)

	ROUTINE puppy_ghost
	lda e_state
	bne @others
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
@sparks:				; every 8th step
	and #7
	dec a
	bne @end
	lda #17				; 8 pixels to each side
	jsr random_below
	sec
	sbc #8
	xba				; * 512
	and #$FF00
	asl a
	ldx #0
	bcc :+
	dex
:	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	lda e_y
	clc
	adc #POS($1000)
	sta new_y
	lda e_y + 2
	adc #0
	sta new_y + 2
	EFFECT EFFECT_BUMP, 1
@end:	NEXT_OBJECT

@others:
	cmp #11
	beq @flickers
	cmp #10
	bne @end
	inc a
	sta e_state
	stz e_timer
	SOUND SOUND_TELEPORT
@flickers:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #GHOST_FLICKERS + 1
	bcs @gone
	lsr a				; two steps there, two steps gone
	lsr a
	bcs @hides
	SHOW
	lda e_timer
	jmp @sparks
@hides:	HIDE
	lda e_timer
	jmp @sparks
@gone:	OBJECT_ENDS
