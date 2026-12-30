; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 293
; NAME ud_blast
; BANK 6
; The large shot from the mouth of the Undead Core (type 293; src/bosses/7_undead_core.inc): straight to the left through everything, 8 pixels a step, two
; pictures and a cloud of smoke behind it in each step. It has no speed of its own. The original's 0x4618C0. States: 0 new, 1 it flies.
UD_BLAST_FAST	= SPEED($1000)
UD_BLAST_GONE	= $4000 / 256		; 32 pixels left of the room, in half pixels

	ROUTINE ud_blast
	lda e_state
	beq @first
@flies:	unless_tick @to_moves
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	ldx #.loword(-16)		; the cloud: up to 16 pixels above, below and right of its middle, the height drawn first
	ldy #16
	jsr random_between
	xba				; * 512
	and #$FF00
	asl a
	bmi @above
	clc
	adc e_y
	sta new_y
	lda e_y + 2
	adc #0
	bra @across
	.if STEPS <> 50
@to_moves:
	jmp @moves
	.endif
@first:	inc e_state
	HOLD HOLD_ACROSS
	bra @flies
@above:	clc
	adc e_y
	sta new_y
	lda e_y + 2
	adc #$FFFF
@across:
	sta new_y + 2
	lda #17
	jsr random_below
	xba
	asl a				; the carry is clear
	adc e_x
	sta new_x
	lda e_x + 2
	adc #0
	sta new_x + 2
	NEW_PLAIN
	MAKE TYPE_CLOUD
@moves:	lda e_x
	sec
	sbc #UD_BLAST_FAST
	sta e_x
	bcs :+
	dec e_x + 2
:	lda e_x + 2
	bmi @left
@end:	NEXT_OBJECT
@left:	lda e_x + 1			; it is left of the room's edge
	cmp #.loword(-UD_BLAST_GONE)
	bpl @end
	OBJECT_ENDS
