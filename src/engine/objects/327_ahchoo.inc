; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 327
; NAME ahchoo
; BANK 3
; The word above Itoh or Sue (326) who sneezes (type 327): it rises for 3 steps, waits for the sneeze, trembles, stands still, and is gone after 70 steps.
; The original's 0x468830. States: 0 rises and waits, 1 trembles and stands still. e_timer = steps it has lived, e_xmark, e_ymark = where it trembles.
; e_parent = who sneezes. All of it goes by the clock of 50, the six pixels up as well: it ends just where the original's does.
AHCHOO_RISES	= TIME(4)
AHCHOO_TREMBLES	= TIME(48)
AHCHOO_ENDS	= TIME(70)
AHCHOO_SNEEZE	= 7			; the other's picture

	ROUTINE ahchoo
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	ldx e_state
	bne @trembles
	cmp #AHCHOO_RISES
	bcs @waits
	lda e_y
	sec
	sbc #POS($400)
	sta e_y
	bcs @waits
	dec e_y + 2
@waits:	ldx e_parent
	beq @lasts
	lda f:RECORDS + r_frame,x
	cmp #AHCHOO_SNEEZE
	bne @lasts
	lda #1
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
@lasts:	lda e_timer
	cmp #AHCHOO_ENDS + 1
	bcs @gone
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS

; State 1
@trembles:
	dex
	bne @lasts
	cmp #AHCHOO_TREMBLES
	bcs @still
	jsr @pixel
	adc e_xmark
	sta e_x
	tya
	adc e_xmark + 2
	sta e_x + 2
	jsr @pixel
	adc e_ymark
	sta e_y
	tya
	adc e_ymark + 2
	sta e_y + 2
	NEXT_OBJECT
@still:	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	bra @lasts

	; @pixel: Y:A = random(-1, 1) pixels, the carry clear. Changes X, t_*
@pixel:	lda #3
	jsr random_below
	ldy #0
	dec a
	bpl :+
	dey
:	xba				; -1 becomes $FFFF: the lower byte goes
	and #$FF00
	asl a
	clc
	rts
