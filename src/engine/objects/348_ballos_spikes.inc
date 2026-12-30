; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 348
; NAME ballos_spikes
; BANK 7
; Spikes, 32 pixels wide, that rise out of the floor before Ballos' last form (type 348; src/bosses/9_ballos.inc). They hurt from the end of their way on.
; The original's 0x46C9B0.
; States: 0 new, 1 they rise, 10 they are there. e_timer = steps of the way.
SPIKES_WAY	= TIME(128)		; the last one does not move any more
SPIKES_HURT	= 2
SPIKES_WIDE	= 32		; pixels, from e_x on
BALLOS_PART_0	= $F000			; the boss's first part as a handle: BOSS_HANDLE of src/bosses
	.if STEPS = 50
SPIKES_RISE	= POS($80)
	.else				; six frames are five steps
SPIKES_RISE	= (POS($80) * 5 + 5) / 6
SPIKES_REST	= POS($80) * 5 - SPIKES_RISE * 5
	.endif

	ROUTINE ballos_spikes
	lda e_state
	beq @first
	dec a
	bne @end
@rises:	unless_tick @between
	lda e_timer
	inc a
	sta e_timer
	cmp #SPIKES_WAY
	bcs @up
	lsr a				; two steps the one picture, two the other
	bcs @same
	and #1
	sta e_frame
	PICTURE_CHANGED
@same:	lda e_y
	sec
	sbc #SPIKES_RISE
@goes:	sta e_y
	bcs @end
	dec e_y + 2
@end:	NEXT_OBJECT
	.if STEPS <> 50
@between:
	lda e_y
	sec
	sbc #SPIKES_REST
	bra @goes
	.endif
@first:	inc e_state
	HOLD HOLD_DOWN
	bra @rises
; They are all the way up
@up:	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	lda #SPIKES_HURT
	sta e_damage
	.if STEPS <> 50
	lda e_y				; exactly where the original's end: their way is a multiple of a quarter of a pixel
	clc
	adc #POS($80) / 2
	and #.loword(-POS($80))
	sta e_y
	bcc :+
	inc e_y + 2
:	.endif
	HOLD 0
	; From now on it belongs to the row that the boss's drawing has on his layer (strip_row): all of them side by side are more sprites than a line has. They come
	; from left to right, and his mark says how far it reaches
	lda e_x + 1
	lsr a				; pixels
	clc
	adc #SPIKES_WIDE
	sta f:RECORDS + BALLOS_PART_0 + r_xmark
	HIDE
	NEXT_OBJECT
