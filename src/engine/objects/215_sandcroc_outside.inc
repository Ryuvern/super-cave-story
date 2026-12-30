; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 215
; NAME sandcroc_outside
; BANK 2
; Crocodile outside (type 215, six in room 53, the Outer Wall): it lies in wait at its place, unseen, and bites when he stands above it. The
; original's 0x451430.
; e_ymark = its place; e_timer = steps in the states 15, 40 and 50. States: 0 it hides, 1 in wait, 15 a moment before the bite, 20 bites, 30 stays
; until it is hit, 40 sinks, 50 waits.
OUTSIDE_BITES_X	= POS($1800)
OUTSIDE_BITES_Y	= POS($1000)
OUTSIDE_SINKS	= SPEED($200)
OUTSIDE_SOON	= TIME(10)
OUTSIDE_OPENS	= TIME(3)
OUTSIDE_DOWN	= TIME(32)
OUTSIDE_WAITS	= TIME(100)
OUTSIDE_HURTS	= 15

	ROUTINE sandcroc_outside
	lda e_state
	dec a
	bne @other
@in_wait:
	WITHIN e_x, p_x, OUTSIDE_BITES_X, @far
	lda p_y				; is he above it, by its place?
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bne @far
	dex
	cpx #OUTSIDE_BITES_Y - 1
	bcs @far
	lda #15
	sta e_state
	stz e_timer
@far:	NEXT_OBJECT

@other:	bpl :+
	jmp @first
:	cmp #30 - 1
	bcc @soon
	bne :+
	jmp @open
:	jmp @closed
; State 15 and 20
@soon:	unless_tick @far
	lda e_state
	cmp #20
	beq @bites
	lda e_timer			; state 15
	inc a
	sta e_timer
	cmp #OUTSIDE_SOON + 1
	bcc @far
	lda #20
	sta e_state
	SOUND SOUND_JAWS
	NEXT_OBJECT

@bites:	lda e_animtimer			; it comes up: four pictures
	inc a
	cmp #OUTSIDE_OPENS + 1
	bcc @same
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	dec a
	beq @seen
	cmp #3 - 1
	bcc @end
	beq @hurts
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #30
	sta e_state
	stz e_timer
	NEXT_OBJECT
@hurts:	lda #OUTSIDE_HURTS
	sta e_damage
	NEXT_OBJECT
@seen:	SHOW
	NEXT_OBJECT
@same:	sta e_animtimer
@end:	NEXT_OBJECT

; State 30: it hurts nobody any more, pushes softly, and waits for a hit
@open:	lda #BIT_SOFT
	tsb e_bits
	stz e_damage
	lda e_shaking
	beq @end
	lda #40				; it was hit
	sta e_state
	stz e_timer
	HOLD HOLD_DOWN
	NEXT_OBJECT

; State 40; the way to state 50 goes through here, too
@closed:
	cmp #40 - 1
	bne @waits
	lda e_timer			; it sinks through the floor
	bne :+
	BITS_ON BIT_NO_WALLS
:	lda e_y
	clc
	adc #OUTSIDE_SINKS
	sta e_y
	bcc :+
	inc e_y + 2
:	unless_tick @still
	lda e_timer
	inc a
	sta e_timer
	cmp #OUTSIDE_DOWN
	bne @still
	lda #BIT_SOFT | BIT_SHOOTABLE
	trb e_bits
	lda #50
	sta e_state
	stz e_timer
	HOLD 0
@still:	NEXT_OBJECT

; State 50: after 100 steps it is back at its place
@waits:	lda e_timer
	cmp #OUTSIDE_WAITS
	bcs @again
	unless_tick @still
	inc e_timer
	NEXT_OBJECT
@again:	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	stz e_state
	stz e_frame
	PICTURE_CHANGED
	HIDE				; the original's picture 0 is empty
	NEXT_OBJECT

; State 0
@first:	lda #1
	sta e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	BITS_OFF BIT_SHOOTABLE | BIT_STOPS_SHOTS | BIT_SOFT | BIT_NO_WALLS
	HIDE
	jmp @in_wait
