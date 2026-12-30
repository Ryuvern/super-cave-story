; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 155
; NAME gaudi_flying
; BANK 4
; BETWEEN x=flyer_rest_x y=flyer_rest_y
; Flying gaudi (type 155): it swings around its place in both directions and spits at Quote. The original's 0x446710. Where: Labyrinth W.
; States: 0 new, 1 flies, 2 its mouth is open. e_xmark, e_ymark = the middle of the swing; e_timer = steps until it opens its mouth, or since then.
; Pictures 0 to 3 are the original's 14, 15, 18, 19.
;
; The swings begin small and grow to their limit within minutes. So its speeds are the original's own, and it is shown between two of its
; steps (shared_between.inc).
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_gaudi.inc"
.include "shared_between.inc"
FLYER_SPEED	= POS($200)
FLYER_AWAY	= POS($1000)
FLYER_SPITS	= SPEED($600)
FLYER_MOUTH	= TIME(30)
	OWN_FIELDS
	OWN "flyer_rest_x", 2
	OWN "flyer_rest_y", 2
FLYER_PULL	= POS($10)
FLYER_FASTEST	= POS($200)

; FLYER_PULLS: speed += the pull towards the goal, nothing when it is just there, and the limit
; Changes: A.
.macro FLYER_PULLS pos, speed, goal
	.local @same, @back, @on, @store, @done
	lda pos + 1			; the second bytes decide, except within half a pixel
	cmp goal + 1
	beq @same
	bmi @on
@back:
	lda speed
	sec
	sbc #FLYER_PULL
	cmp #.loword(-FLYER_FASTEST)
	bpl @store
	lda #.loword(-FLYER_FASTEST)
	bra @store
@same:	sep #$20
	.a8
	lda pos
	cmp goal
	rep #$20
	.a16
	beq @done
	bcs @back
@on:
	lda speed
	clc
	adc #FLYER_PULL
	cmp #FLYER_FASTEST + 1
	bmi @store
	lda #FLYER_FASTEST
@store:	sta speed
@done:
.endmacro
; FLYER_BEGINS: one direction of its beginning: a speed at a random angle, and the middle of the swing a quarter of a turn further, 8 pixels away at
; most
; In:      times = cosine_times or sine_times.
; Changes: A, X, Y, t_*, o_1, w_1.
.macro FLYER_BEGINS pos, speed, goal, times
	jsr random_next
	and #$00FF
	sta o_1
	ldx #FLYER_SPEED
	stx w_1
	jsr times
	sta speed
	lda #FLYER_AWAY
	sta w_1
	lda o_1
	clc
	adc #64
	jsr times
	ldx #0
	cmp #0
	bpl :+
	dex
:	clc
	adc pos
	sta goal
	txa
	adc pos + 2
	sta goal + 2
.endmacro

	ROUTINE gaudi_flying
	BETWEEN_BEGINS e_flyer_rest_x, e_flyer_rest_y
	.if STEPS <> 50
	stz e_flyer_rest_x		; asleep it is where the original has it, and nothing is left of its last step
	stz e_flyer_rest_y
	.endif
	GAUDI_SLEEPS LOOKS
	lda e_state
	FAR_BEQ @first
@flies:
	lda e_frame			; its wings, or its mouth
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda e_state
	dec a
	FAR_BNE @mouth
	lda e_timer
	FAR_BEQ @opens
	dec a
	sta e_timer
@pulls:	FLYER_PULLS e_x, e_xspeed, e_xmark
	FLYER_PULLS e_y, e_yspeed, e_ymark
	MOVE_X
	MOVE_Y
	lda e_hp
	cmp #GAUDI_LIFE
	bpl @end
	GAUDI_BEATEN
@end:	BETWEEN_ENDS e_flyer_rest_x, e_flyer_rest_y
@first:	jmp @begins
@opens:	lda #2
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	jmp @pulls

@mouth:	lda e_timer
	inc a
	sta e_timer
	cmp #FLYER_MOUTH + 1
	bpl @spits
	jmp @pulls
@spits:	lda #1
	sta e_state
	NEW_HERE
	jsr angle_to_player
	sta o_1
	lda #13				; random(-6, 6)
	jsr random_below
	sec
	sbc #6
	clc
	adc o_1
	sta o_1
	ldx #FLYER_SPITS
	stx w_1
	jsr cosine_times
	sta new_xspeed
	lda o_1
	jsr sine_times
	sta new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	MAKE TYPE_GAUDI_FLYING_SHOT
	lda p_flags			; no sound in the ending, where he is hidden
	and #2
	bne :+
	SOUND SOUND_ENERGY_SHOT
:	jsr @waits
	stz e_frame
	PICTURE_CHANGED
	jmp @pulls

@begins:
	FLYER_BEGINS e_x, e_xspeed, e_xmark, cosine_times
	FLYER_BEGINS e_y, e_yspeed, e_ymark, sine_times
	HOLD HOLD_ACROSS | HOLD_DOWN
	jsr @waits
	stz e_frame
	PICTURE_CHANGED
	inc e_state
	jmp @flies

; @waits: e_timer = random(70, 150) steps until it spits again. Changes A, X, Y, t_1, t_3
@waits:	lda #150 - 70 + 1		; random(70, 150)
	jsr random_below
	clc
	adc #TIME(70)
	sta e_timer
	rts
