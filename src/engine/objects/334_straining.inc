; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 334
; NAME straining
; BANK 3
; The lines beside somebody who strains (type 334): Curly, or Quote. The script of the Boulder Chamber (room 44) makes them. Two pictures, 8 steps each, for
; 64 steps. The original's 0x469290. States: 0 new, 10 they are there. e_timer = their steps.
STRAIN_ENDS	= TIME(64)

	ROUTINE straining
	lda e_state
	beq @first
@counts:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #STRAIN_ENDS
	bcs @gone
	lsr a				; bit 3 is the picture
	lsr a
	lsr a
	and #1
	cmp e_frame
	beq @end
	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS
; State 0: beside her, looking left, or beside Quote
@first:	lda #10
	sta e_state
	lda e_dir
	cmp #DIR_LEFT
	bne @his
	lda e_x				; hers: the script puts them on her
	clc
	adc #POS($1400)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	sec
	sbc #POS($2400)
	sta e_y
	bcs @done
	dec e_y + 2
	bra @done
@his:	lda p_x
	sec
	sbc #POS($1400)
	sta e_x
	lda p_x + 2
	sbc #0
	sta e_x + 2
	lda p_y
	sec
	sbc #POS($400)
	sta e_y
	lda p_y + 2
	sbc #0
	sta e_y + 2
@done:	jmp @counts
