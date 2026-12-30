; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 191
; NAME water_level
; BANK 2
; SHARED core_blows 2
; BETWEEN y=water_between
; The level of the water in the Core's rooms (type 191, rooms 46 and 47), as an object that nobody sees: it swings up and down, and scripts let the
; waves grow (state 20) or the water rise to the top of the room (30). The original's 0x44D740. core_blows: the Core blows, so the water does not
; rise.
; States: 0 its first step, 10 calm water, 20 and 21 higher waves for 1000 steps, 22 it rises until it is at the top or the Core blows, and goes back
; to 21, 30 it rises and stays there. e_ymark = the height around which it swings.
; Its speed is the original's own, and the level is shown between two of its steps: a pull of 4 has no whole number at 60 steps.
.include "shared_moves.inc"
.include "shared_between.inc"
.include "shared_swing.inc"
OWN_FIELDS
OWN "water_was_wild", 2
OWN "water_between", 2
WATER_CALM_PULL	= POS(4)
WATER_CALM_MOST	= POS($100)
WATER_CALM_CUTS	= WATER_CALM_MOST + WATER_CALM_PULL	; SWING brings this back to the limit
WATER_WILD_PULL	= POS(4)
WATER_WILD_MOST	= POS($200)
WATER_WAVES	= TIME(1000)
WATER_TOP	= POS(64 * PIXEL)

	ROUTINE water_level
	.if STEPS <> 50
	lda step50
	bne :+
	LAST_PART e_y, e_water_between
	jmp @shows
:	WHERE_IT_IS e_y, e_water_between
	.endif
	lda e_state
	cmp #10
	beq @calm
	cmp #20
	bcc @first
	ldx #1				; its speed may be beyond the limit of the calm water from now on
	stx e_water_was_wild
	jmp @wild
; Back in the calm water its speed is cut to where SWING goes on as the original does
@back_from:
	stz e_water_was_wild
	lda e_yspeed
	clc
	adc #WATER_CALM_CUTS
	cmp #2 * WATER_CALM_CUTS + 1
	bcc @swings
	lda #WATER_CALM_CUTS
	bit e_yspeed
	bpl :+
	lda #.loword(-WATER_CALM_CUTS)
:	sta e_yspeed
	bra @swings
@first:	cmp #0
	jne @level
	lda #10
	sta e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #WATER_CALM_MOST + WATER_CALM_PULL	; the original's $200 is cut down to its limit in the same step
	sta e_yspeed
	bra @swings
@calm:	lda e_water_was_wild			; does it come from the higher waves?
	bne @back_from
@swings:
	SWING e_y, e_yspeed, e_ymark, WATER_CALM_PULL, WATER_CALM_MOST
@level:
	BETWEEN_PART
	SHOWN e_y, e_yspeed, e_water_between
; The level is told to the walls and to the drawing
@shows:	lda e_y
	sta water_y
	lda e_y + 2
	sta water_y + 2
	lda #1				; the walls ask for its level in each step
	sta water_moves
	NEXT_OBJECT
@wild:	cmp #20
	beq @begins
	cmp #22
	bcc @waves
	bne @fills
	jmp @rises
@fills:	cmp #30
	bne @on
	jsr @up
	bra @on
@begins:
	inc e_state
	stz e_timer
@waves:	SWING e_y, e_yspeed, e_ymark, WATER_WILD_PULL, WATER_WILD_MOST
	lda e_timer
	inc a
	sta e_timer
	cmp #WATER_WAVES + 1
	bcc @on
	inc e_state
@on:	jmp @level

; State 22: up, until the Core blows or it is at the top
@rises:	jsr @up
	lda core_blows
	bne @back
	lda e_y + 2
	bmi @back
	bne @on
	lda e_y
	cmp #WATER_TOP
	bcs @on
@back:	lda #21
	sta e_state
	stz e_timer
	jmp @on

	; Up by a growing speed, and down again when it is above the room. Changes A, e_yspeed, e_y
@up:	lda e_y + 2
	bmi @down
	lda e_yspeed
	sec
	sbc #WATER_WILD_PULL
	cmp #.loword(-WATER_WILD_MOST)
	bpl @moves
	lda #.loword(-WATER_WILD_MOST)
	bra @moves
@down:	lda e_yspeed
	clc
	adc #WATER_WILD_PULL
	cmp #WATER_CALM_MOST + 1
	bmi @moves
	lda #WATER_CALM_MOST
@moves:	sta e_yspeed
	MOVE_BY_A e_y
	rts
