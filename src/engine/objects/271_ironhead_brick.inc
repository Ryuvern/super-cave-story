; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 271
; NAME ironhead_brick
; BANK 5
; SPRITES 224 225
; A block in the Ironhead's stream (type 271, Main Artery, room 31), one of nine small ones or the big one: it crosses the room between floor and ceiling,
; bounces off both, and is gone 16 pixels outside of the room. 272 makes it. The original's 0x45C230.
; States: 0 new, 1 flies. e_frame = which of the small ones it is.
.include "shared_moves.inc"
BRICK_BIG_HALF	= 12			; pixels from the middle of the big one to each side
BRICK_CEILING	= POS($1000)
BRICK_FLOOR	= POS($1D000)
BRICK_MOST	= POS($1800)		; the most from its middle to its edge
BRICK_OUT	= POS($2000)		; so far out of the room it is gone

; Twice the effect of a bump, `down` (POS, less than 0: up) from its middle. Changes A, X, Y, new_*
.macro BRICK_BUMPS down
	NEW_BESIDE 0, down
	EFFECT EFFECT_BUMP
	EFFECT EFFECT_BUMP
.endmacro

	ROUTINE ironhead_brick
	ldx e_xspeed			; it stays in X as long as it flies to the left, freely
	bpl @right			; none in the game goes to the right
	lda e_x + 1
	bmi @before
@free:	lda e_yspeed
	bmi @up
	tay
	lda e_y + 1
	cmp #(BRICK_FLOOR - BRICK_MOST) / 256
	bpl @near
	tya
	clc
	adc e_y
	sta e_y
	bcc @left
	inc e_y + 2
@left:	txa
	clc
	adc e_x
	sta e_x
	bcs :+
	dec e_x + 2
:	NEXT_OBJECT
; It rises: the same, as long as it is far from the ceiling
@up:	tay
	lda e_y + 1
	cmp #(BRICK_CEILING + BRICK_MOST) / 256
	bmi @near
	tya
	clc
	adc e_y
	sta e_y
	bcs @left
	dec e_y + 2
	bra @left
; Its middle is left of the room, A = e_x + 1
@before:
	cmp #.loword(-(BRICK_OUT / 256))
	bcs @free
@gone:	OBJECT_VANISHES
; Its speed across is not less than 0: it is new, or it flies to the right, with all limits asked in each step
@right:	beq @new
	lda e_x + 1
	bmi @near
	sec
	sbc map_right
	bcc @near
	cmp #BRICK_OUT / 256
	bcc @near
	bne @gone
	lda e_x - 1			; just there: its lowest byte
	cmp #$0100
	bcs @gone
	bra @near
@new:	jmp @first

@near:	lda e_yspeed			; every way to fly, and near floor or ceiling
	bpl @near_floor
	jmp @near_ceiling
; It moves; if it flies down and its lower edge is below the floor, it turns round first
@near_floor:
	lda e_yspeed
	beq @on
	lda e_y				; its lower edge below the floor?
	clc
	adc e_hit_bottom
	tax
	lda e_y + 2
	adc #0
	cpx #.loword(BRICK_FLOOR + 1)
	sbc #.hiword(BRICK_FLOOR + 1)
	bmi @on
	lda e_yspeed
	eor #$FFFF
	inc a
	sta e_yspeed
	BRICK_BUMPS POS($1000)
@on:	MOVE_Y
	MOVE_X
	NEXT_OBJECT
; It rises near the ceiling: if its upper edge is above it, it turns round
@near_ceiling:
	lda e_y				; its upper edge above the ceiling?
	sec
	sbc e_hit_top
	tax
	lda e_y + 2
	sbc #0
	bmi :+
	bne @on
	cpx #BRICK_CEILING
	bcs @on
:	lda e_yspeed
	eor #$FFFF
	inc a
	sta e_yspeed
	BRICK_BUMPS -POS($1000)
	jmp @near_floor			; as in the original, which asks for the floor now

; Its first step: one of ten is the big one; its speed is drawn: 1 to 2 of the original's pixels in a step across, up to 1 up or down
@first:	lda e_state
	beq :+
	jmp @near			; it does not move across
:	inc e_state
	lda #10
	jsr random_below
	cmp #9
	beq @big
	sta e_frame
	PICTURE_CHANGED
@speeds:
	lda #512 - 256 + 1
	jsr random_below
	clc
	adc #256
	asl a
	SPEED_IS_A
	ldx e_dir
	dex
	bne :+
	eor #$FFFF			; to the left
	inc a
:	sta e_xspeed
	lda #2 * 512 + 1
	jsr random_below
	sec
	sbc #512
	SPEED_IS_A
	sta e_yspeed
	HOLD_BY_SPEED
	jmp @near
; The big one: another sprite and a hit box of 12 pixels to each side
@big:	SPRITE 225
	lda #BRICK_BIG_HALF
	sta t_1
	sta t_2
	sta t_3
	sta t_4
	jsr object_hit_box		; X = its handle
	jmp @speeds
