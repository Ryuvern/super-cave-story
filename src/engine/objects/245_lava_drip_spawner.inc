; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 245
; NAME lava_drip_spawner
; BANK 2
; SPRITES 346
; A leak of lava (type 245) in the Last Cave (rooms 63 and 67): a drop grows under the ceiling, trembles and falls (244). Its event is the first
; wait, its flag every later one. The original's 0x455C10. Picture 0 is an empty one.
; States: 0 its first step, 1 waits, 10 the drop grows. e_xmark = its x; e_timer = steps that it still waits.
LAVA_DROP_GROWS	= TIME(10)

	ROUTINE lava_drip_spawner
	unless_tick @end
	lda e_state
	dec a
	bne @other
@waits:	lda e_timer
	beq @begins
	dec a
	sta e_timer
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_event
	sta e_timer
	HIDE
	bra @waits
@begins:
	lda #10
	sta e_state
	stz e_animtimer
	jmp @trembles
@other:	bmi @first
	cmp #10 - 1
	beq :+
	jmp @trembles
; State 10: the next of three pictures, and then it falls
:	lda e_animtimer
	inc a
	cmp #LAVA_DROP_GROWS + 1
	bcc @same
	lda e_frame
	inc a
	cmp #4
	bcc :+
	jmp @falls
:	sta e_frame
	cmp #1
	bne :+
	SHOW
:	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@trembles:				; a pixel to the right in two steps of four
	lda e_animtimer
	lsr a
	bcs @end			; as in the step before
	lsr a
	lda e_xmark
	ldx e_xmark + 2
	bcs @there
	adc #POS(PIXEL)
	bcc @there
	inx
@there:	sta e_x
	stx e_x + 2
	NEXT_OBJECT

; The drop is an object of its own from now on, and the leak waits again
@falls:	stz e_frame
	lda #1
	sta e_state
	lda e_flag
	sta e_timer
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_LAVA_DRIP
	HIDE
	stz e_animtimer
	jmp @trembles
