; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 67
; NAME misery_float
; BANK 1
; BETWEEN x=misery_rest_x y=misery_rest_y
; Misery appears in the air and floats, comes down, and casts her spells (type 67). Scripts make her in the Shack, in the Sand Zone, in the Core and
; elsewhere. The original's 0x4345E0. e_xmark, e_ymark = where she appeared.
; States: 0 new, 1 appears, 10 begins to float, 11 floats, 13 comes down, 14 stands, 15 and 16 make her bubble (66), 20 and 21 she leaves,
; 25 to 27 a spell.
; She has no speed to the side: no script and no line of hers gives her one.
; Sounds: 29 she appears, 23 she lands, 21 the bubble, 101 the thunder.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_misery.inc"
.include "shared_between.inc"
.include "shared_teleport.inc"
.include "shared_swing.inc"
OWN_FIELDS
OWN "misery_free", 2			; no walls count for her any more, by her own word
OWN "misery_rest_x", 2
OWN "misery_rest_y", 2
MISERY_COMES	= TIME(32)
MISERY_FALL	= POS($40)
MISERY_FASTEST	= POS($5FF)

	ROUTINE misery_float
	FLIES_BEGINS e_misery_rest_x, e_misery_rest_y
	lda e_state
	cmp #14
	jeq @stands
	cmp #11
	jne @other
@floats:
	lda e_y				; just at the place there is no pull
	cmp e_ymark
	bne @swings
	lda e_y + 2
	cmp e_ymark + 2
	beq @same
@swings:
	SWING e_y, e_yspeed, e_ymark, POS($10), POS($100)
	bra @has_floated
@same:	MOVE_Y
@has_floated:
	MISERY_BLINKS 0, 1, @finish

@stands:
	lda e_yspeed			; none, but for a script that stops her on her way
	beq :+
	MOVE_BY_A e_y
:	MISERY_BLINKS 2, 3, @finish

@other:	jcs @above_11
	dec a
	jmi @first
	beq @comes
	cmp #10 - 1
	bne @moves_1
@begins:
	inc e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	lda #POS($100)		; the original says $200 and cuts it at once
	sta e_yspeed
	HOLD HOLD_DOWN
	MOVE_Y
	jmp @blinks
@moves_1:
	jmp @moves
; 1: she appears from the top down, a row of pixels more in every two steps, and shakes to the side
@comes:
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_COMES
	bne :+
	lda #10
	sta e_state
:	lda #3				; she shakes: a pixel to the left, none, or one to the right
	jsr random_below
	dec a
	xba
	and #$FF00
	asl a
	.if UNIT = 1024
	asl a
	.endif
	php
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	plp
	bpl :+
	dec a
:	sta e_x + 2
	lda e_x
	PUT_X
	lda e_state
	cmp #1
	jne @is_there
	lda e_animtimer
	cmp #MISERY_COMES
	bpl @is_there
	inc a
	sta e_animtimer
	CUT_IS_A 1, still
@moves:
	MOVE_Y
	jmp @finish
@is_there:
	CUT_WHOLE
	bra @moves

@above_11:
	cmp #13
	beq @comes_down
	bcc @moves
	cmp #16
	jeq @bubble_goes
	jcc @bubble
	cmp #21
	jeq @away_goes
	cmp #20
	jeq @away
	cmp #26
	jeq @spell_goes
	cmp #27
	jeq @spell_waits
	cmp #25
	jeq @spell
	bra @moves
; 13: she falls until she stands. From then on no wall counts for her
@comes_down:
	MISERY_SHOWS 1
	HOLD HOLD_DOWN
	lda e_yspeed
	clc
	adc #MISERY_FALL
	cmp #MISERY_FASTEST + 1
	bmi :+
	lda #MISERY_FASTEST
:	sta e_yspeed
	bit e_touch
	bpl @moves_too
	SOUND SOUND_LANDS
	stz e_yspeed
	HOLD 0
	lda #14
	sta e_state
	BITS_ON BIT_NO_WALLS
	inc e_misery_free
	jmp @stands
@moves_too:
	jmp @moves
	MISERY_MAKES_BUBBLE @bubble, @bubble_goes, @moves_too, @stands
	MISERY_LEAVES @away, @away_goes, @moves_too, POS($20)
	MISERY_CASTS @spell, @spell_goes, @spell_waits, @moves_far, @calm
@moves_far:
	jmp @moves
@calm:	lda #14
	sta e_state
	jmp @stands
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	stz e_frame
	PICTURE_CHANGED
	SOUND SOUND_TELEPORT
	jmp @comes
@blinks:
	MISERY_BLINKS 0, 1, @finish
@finish:
	.if STEPS <> 50
	lda e_state
	cmp #20
	bcc :+
	cmp #21 + 1
	bcs :+
	inc e_misery_free		; MISERY_LEAVES
:	lda e_misery_free
	jne @shown
	.endif
	FLIES_ENDS e_misery_rest_x, e_misery_rest_y, , @shown
