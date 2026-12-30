; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The player against the parts of a boss: 0x419450. Part after part in their order, as the original; each one changes the player at once.
; A part can be larger than an object may be for the engine's contact (Heavy Press: 60 pixels up, 48 down), so all tests here
; are exact in 32 bits first. All routines here: NEAR, D = 0, DB = 0, BMAP = BOSS_BLOCK, and they leave it so.
; What a part may be:
;   not solid   each side of its hit box up to 124 pixels
;   hard        up to 58 pixels to a side (r_hit_back) and 111 pixels from top to bottom (boss_hard): with his own box that is what
;               16 bits hold. The largest in the game is the Heavy Press, 40 to a side and 108 tall.
;   soft        the engine's solid_soft, which holds for a box of up to 61 pixels up and 54 to a side once the boxes are known to meet,
;               and here also not more than 111 from top to bottom
.include "bosses.inc"
.include "names.inc"
.segment "ENGINE"

PART_REACH	= 136 * MID		; a part further away in x cannot touch him: 124 for its box, 5 for his, and to spare
PUSH		= SPEED($200)		; as in the engine's contact.s
HARD_LANDING	= SPEED($400)

; Locals: the engine's, which nobody else uses during the contact
c_part		= w_index		; offset of the part
c_dxh		= w_wall_x		; high words of player - part; the low ones are w_dx, w_dy
c_dyh		= w_wall_y
c_s		= w_left		; back + his side
c_t		= w_span_x		; dx + c_s: 0 < c_t < 2 * c_s when they can meet
c_top		= w_right		; top + his bottom
c_h		= w_top			; top + bottom + his top and bottom
c_u		= w_span_y		; dy + c_top: 0 < c_u < c_h
c_fix		= w_bottom
c_p		= w_reached_x		; products, 32 bits
c_q		= w_reached_y

; BETWEEN_17 low, high: goes on when 0 < distance + w_1 < the width, else to `none`. The width is w_2 with bit 15 of c_fix as its 17th
; bit, the distance has 32 bits. Changes A, Y.
.macro BETWEEN_17 low, high
	.local small, in
	lda low
	clc
	adc w_1
	tay
	lda high
	adc #0
	beq small
	dec a
	bne none			; 128 pixels or more, or to the other side
	bit c_fix
	bpl none
	cpy w_2
	bcs none
	bra in
small:	tya
	beq none
	bit c_fix
	bmi in
	cmp w_2
	bcs none
in:
.endmacro

; boss_contact: D = 0, DB = 0, BMAP = BOSS_BLOCK; the player is alive and not hidden. Changes A, X, Y.
; A part that is not alive costs 24 cycles, one that does nothing to him 39, one that is far away in x 61, one whose own box he is not near 105 to 145.
; Only then come the exact tests in 32 bits (part_touch), 200 cycles and more.
boss_contact:
	ldx #0
@part:	lda a:PARTS + r_type,x
	beq @next
	lda a:PARTS + r_bits,x		; nothing happens when he touches it: most parts of Monster X and Omega are like that
	and #BIT_SOFT | BIT_HARD | BIT_TOUCH_EVENT | BIT_TALK_EVENT | BIT_FRONT_ONLY	; the last one hurts with a damage of 0, too
	ora a:PARTS + r_damage,x
	beq @next
	lda p_x + 1			; the second bytes: the distance in x, to 1/256 of a pixel's unit
	sec
	sbc a:PARTS + r_x + 1,x
	bpl :+
	eor #$FFFF
:	cmp #PART_REACH
	bcs @next
	sta w_1
	; Nearer: against the part's own box, still in the second bytes, with 3 of their units to spare for what they cut off
	lda a:PARTS + r_hit_back,x
	cmp a:PARTS + r_hit_front,x
	bcs :+
	lda a:PARTS + r_hit_front,x
:	xba
	and #$00FF
	clc
	adc #(PLAYER_SIDE >> 8) + 3
	cmp w_1
	bcc @next
	lda p_y + 1
	sec
	sbc a:PARTS + r_y + 1,x
	bpl @below
	eor #$FFFF
	sta w_1
	lda a:PARTS + r_hit_top + 1,x
	bra @tall
@below:	sta w_1
	lda a:PARTS + r_hit_bottom + 1,x
@tall:	and #$00FF
	clc
	adc #(PLAYER_TOP >> 8) + 3
	cmp w_1
	bcc @next
	jsr part_touch
@next:	txa
	clc
	adc #RECORD_SIZE
	tax
	cmp a:boss_span
	bcc @part
	rts

; part_touch: one living part against him, exactly: what it does to his place and speed, and what follows when they touch (`touched`).
; In: X = its offset. Keeps X. Changes A, Y, the locals above, w_*, and of the player p_x, p_y with p_low_x, p_low_y, his speeds, p_touch, p_flags,
; p_question, p_invincible and his life, at 60 steps ride_x, ride_y, too; a sound or a script may begin.
part_touch:
	stx c_part
	stz w_touch
	lda p_x
	sec
	sbc a:PARTS + r_x,x
	sta w_dx
	lda p_x + 2
	sbc a:PARTS + r_x + 2,x
	sta c_dxh
	lda p_y
	sec
	sbc a:PARTS + r_y,x
	sta w_dy
	lda p_y + 2
	sbc a:PARTS + r_y + 2,x
	sta c_dyh
	lda a:PARTS + r_bits,x
	sta w_bits
	bit #BIT_SOFT | BIT_HARD
	beq @open
	jmp solid
@open:
	; Not solid: his middle, 2 pixels to each side, against the hit box (0x418B10). The box has its front where the part looks
	lda a:PARTS + r_dir,x
	cmp #DIR_LEFT
	beq @left
	lda a:PARTS + r_hit_back,x
	ldy a:PARTS + r_hit_front,x
	bra @sides
@left:	lda a:PARTS + r_hit_front,x
	ldy a:PARTS + r_hit_back,x
@sides:	clc				; A = the left side, Y = the right one
	adc #PLAYER_POINT
	sta w_1
	tya
	clc
	adc #PLAYER_POINT
	adc w_1
	sta w_2
	ror c_fix			; the 17th bit: a box of more than 124 pixels, and then every distance of 16 bits is inside
	BETWEEN_17 w_dx, c_dxh		; 0 < dx + left + 2 pixels < left + right + 4 pixels
	lda a:PARTS + r_hit_top,x
	clc
	adc #PLAYER_POINT
	sta w_1
	lda a:PARTS + r_hit_bottom,x
	clc
	adc #PLAYER_POINT
	adc w_1
	sta w_2
	ror c_fix
	BETWEEN_17 w_dy, c_dyh
	lda #TOUCH_LEFT			; the original's 1
	sta w_touch
	jmp touched
none:	rts

; Solid. Every rule of both kinds asks that the boxes meet: |dx| < back + his side, and dy between -(top + his bottom) and
; bottom + his top. So that is tested first, exactly.
solid:
	lda a:PARTS + r_hit_back,x
	sta w_back
	clc
	adc #PLAYER_SIDE
	sta c_s
	clc
	adc w_dx
	sta c_t
	lda c_dxh
	adc #0
	bne none
	lda c_t
	beq none
	sec
	sbc c_s
	bcc :+
	cmp c_s
	bcs none
:	lda a:PARTS + r_hit_top,x
	sta w_upper
	clc
	adc #PLAYER_BOTTOM
	sta c_top
	lda a:PARTS + r_hit_bottom,x
	sta w_lower
	clc
	adc #PLAYER_TOP
	adc c_top
	sta c_h
	lda w_dy
	clc
	adc c_top
	sta c_u
	lda c_dyh
	adc #0
	bne none
	lda c_u
	beq none_2
	cmp c_h
	bcs none_2
	lda a:PARTS + r_xspeed,x
	sta w_xspeed
	lda a:PARTS + r_yspeed,x
	sta w_yspeed
	lda w_bits
	lsr a				; BIT_SOFT comes first, as in the original
	bcc @hard
	jsr solid_soft
	.if STEPS <> 50
	lda w_touch
	and #TOUCH_FLOOR
	.endif
	bra @both
@hard:	jsr boss_hard
	.if STEPS <> 50
	lda w_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT
	.endif
@both:	ldx c_part
	.if STEPS <> 50
	tay				; for the drawing (ride_shown, src/join/ride.s): whom he stands on, or who holds him from the side
	beq @noted
	txa
	clc
	adc #BOSS_HANDLE
	sta f:ride_x
	tya
	bpl @noted
	txa
	clc
	adc #BOSS_HANDLE
	sta f:ride_y
@noted:	.endif
	lda w_touch
	bne :+
none_2:	rts
:	tsb p_touch
	; What it means that they touch: a script, hurt, talk. w_touch = the sides of him that touch, X = the part
; Once a script runs, also one that has just begun here, only a part with BIT_FRONT_ONLY still hurts him, and nobody talks.
touched:
	lda game_flags
	and #GAME_SCRIPT
	bne @hurt
	lda a:PARTS + r_bits,x
	and #BIT_TOUCH_EVENT
	beq @hurt
	lda a:PARTS + r_event,x
	jsr script_start
	stz p_question
@hurt:	lda a:PARTS + r_bits,x
	and #BIT_FRONT_ONLY
	beq @any_side
	lda w_touch			; only the side that moves towards him; each side asks for itself
	and #TOUCH_RIGHT
	beq :+
	lda a:PARTS + r_xspeed,x
	bpl :+
	lda a:PARTS + r_damage,x
	jsr player_hurt
	ldx c_part
:	lda w_touch
	and #TOUCH_LEFT
	beq @talk
	lda a:PARTS + r_xspeed,x
	beq @talk
	bmi @talk
	bra @hurts
@any_side:
	lda a:PARTS + r_damage,x
	beq @talk
	lda game_flags
	and #GAME_SCRIPT
	bne @talk
@hurts:	lda a:PARTS + r_damage,x
	jsr player_hurt
	ldx c_part
@talk:	lda game_flags
	and #GAME_SCRIPT
	bne @done
	lda p_flags
	and #PLAYER_ASKS
	beq @done
	lda a:PARTS + r_bits,x
	and #BIT_TALK_EVENT
	beq @done
	lda a:PARTS + r_event,x
	jsr script_start
	stz p_xspeed
	stz p_question
@done:	rts

; boss_hard: the player against a hard part, 0x418C20. In: c_s, c_t, c_top, c_h, c_u as above, w_back, w_upper, w_lower, w_xspeed,
; w_yspeed, w_bits. Returns A = w_touch = the sides of him that touch. Changes X, Y, c_fix, c_p, c_q, w_1, his place and speed (p_x, p_y, p_xspeed,
; p_yspeed, with p_low_x, p_low_y); may ask for sound 23. Whether he is beside it or above and below follows from the slope of the line between the
; two middles against that of the hit box: top / back < |dy| / |dx|. As products, so that nothing is rounded.
boss_hard:
	stz w_touch
	lda c_t
	sec
	sbc c_s
	bcs :+
	eor #$FFFF
	inc a
:	bne :+
	lda #1				; as in the original
:	ldy w_upper
	jsr umul			; top * |dx|
	lda c_p
	sta c_q
	lda c_p + 2
	sta c_q + 2
	lda c_u
	sec
	sbc c_top
	bcs :+
	eor #$FFFF
	inc a
:	ldy w_back
	bne :+
	ldy #1
:	jsr umul			; |dy| * back
	lda c_q
	cmp c_p
	lda c_q + 2
	sbc c_p + 2
	bcc :+
	jmp beside
:
; Above or below. His head under the part's middle: c_u > top + his bottom + his top
	lda c_top
	clc
	adc #PLAYER_TOP
	cmp c_u
	bcs @not_under
	lda p_yspeed
	sec
	sbc w_yspeed
	bpl @no_push
	lda c_h				; it comes down on him: p_y = its bottom + his top + 1 pixel
	sec
	sbc c_u
	clc
	adc #1 * PIXEL
	clc
	adc p_y
	sta p_y
	bcc :+
	inc p_y + 2
:	jsr y_moved
	lda w_yspeed
	sta p_yspeed
	bra @under
@no_push:
	lda p_yspeed
	bpl @under
	stz p_yspeed
@under:	lda #TOUCH_UP
	tsb w_touch
@done:	lda w_touch
	rts
@not_under:				; his feet between the top of the part and 3 pixels below its middle: c_u < top + 3 pixels
	lda w_upper
	clc
	adc #3 * PIXEL
	cmp c_u
	beq @done
	bcc @done
	lda p_yspeed
	sec
	sbc w_yspeed
	bmi :+
	cmp #HARD_LANDING + 1
	bcc :+
	lda #SOUND_LANDS
	jsr sound_new
:	lda p_unit
	cmp #1
	beq @put
	lda w_bits
	and #BIT_BOUNCY
	beq @carries
	lda w_yspeed
	sec
	sbc #PUSH
	sta p_yspeed
	bra @floor
@carries:
	lda p_touch
	bmi @done			; TOUCH_FLOOR: he stands on the ground
	lda w_yspeed
	sec
	sbc p_yspeed
	bpl @done
	jsr @on_top
	lda w_yspeed
	sta p_yspeed
	lda w_xspeed			; and rides along
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc p_x
	sta p_x
	tya
	adc p_x + 2
	sta p_x + 2
	jsr place_player
	bra @floor
@put:	jsr @on_top
@floor:	lda #TOUCH_FLOOR
	tsb w_touch
	lda w_touch
	rts
@on_top:				; p_y = top of the part, one pixel into it: p_y + 1 pixel - c_u
	lda #1 * PIXEL
	sec
	sbc c_u
	ldy #0
	bcs :+
	dey
:	clc
	adc p_y
	sta p_y
	tya
	adc p_y + 2
	sta p_y + 2
; p_y has changed: p_low_y goes with it, as place_player does it for x. Changes A
y_moved:
	lda p_y + 1
	sec
	sbc #REACH_Y + 1
	sta p_low_y
	rts

; The other half of boss_hard: he is beside the part. He gets at least its speed and stands at its side. In and out as boss_hard
beside:	; To his left: c_t > c_s + his side
	lda c_s
	clc
	adc #PLAYER_SIDE
	cmp c_t
	bcs @not_left
	lda p_xspeed
	sec
	sbc w_xspeed
	bpl :+
	lda w_xspeed
	sta p_xspeed
:	lda c_t				; p_x = its back + his side: p_x + 2 * c_s - c_t
	sec
	sbc c_s
	sta w_1
	lda c_s
	sec
	sbc w_1
	clc
	adc p_x
	sta p_x
	bcc :+
	inc p_x + 2
:	jsr place_player
	lda #TOUCH_LEFT
	tsb w_touch
	bra @done			; both sides at once cannot be
@not_left:				; to his right: c_t < back
	lda c_t
	cmp w_back
	bcs @done
	lda w_xspeed
	sec
	sbc p_xspeed
	bpl :+
	lda w_xspeed
	sta p_xspeed
:	lda p_x				; p_x - c_t
	sec
	sbc c_t
	sta p_x
	bcs :+
	dec p_x + 2
:	jsr place_player
	lda #TOUCH_RIGHT
	tsb w_touch
@done:	lda w_touch
	rts

; umul: c_p = A * Y, both unsigned, 32 bits. The chip multiplies signed numbers, so the high word is corrected. Changes A.
umul:
	sta FACTOR_1
	sty FACTOR_2
	stz c_fix
	cmp #$8000
	bcc :+
	sty c_fix
:	cpy #$8000
	bcc :+
	clc
	adc c_fix
	sta c_fix
:	lda PRODUCT
	sta c_p
	lda PRODUCT + 2
	clc
	adc c_fix
	sta c_p + 2
	rts
