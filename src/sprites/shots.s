; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Shots, their trails, effects, rising numbers and the stars of the Whimsical Star go into the sprite table as objects do: pictures made of code,
; entries filled through the stack, and for the line manager the word that says what an entry is. In a frame:
;   objects, draw_shots, Quote, draw_stars, draw_effects, draw_numbers. What is drawn later is in front. The trails are objects in the original, so they come
;   first of all in draw_shots, behind the shots that make them.
;
; SA-1, A16, X16, D = DRAW_D, called with jsl, any DB. No arguments: the camera and the place in the table are the drawing's. All change A, X, Y.
; $223F has to be $80, and the window at $6000 is not touched. After any of these but draw_stars, draw_objects needs a draw_use first: they use some of its words
; for other things (small.inc).
.include "draw.inc"
.include "slots.inc"
.include "small.inc"
WHO_BEHIND	= 7			; as in platform.inc
.export shots_say_behind : far = WHO_BEHIND	; src/join/agree_platform.s holds it against the platform's
.p816
.import draw_sprite, draw_objects_done
.import small_begin_16, small_begin_8, trails_begin_16, trails_begin_8
.import small_effects
.import small_fx : far, small_glyphs : far, small_usual : far
.import ROOM_SMALL : far
.import far_shots_all : far, far_fx_link : far, far_fx_go : far, far_trail_link : far, far_trail_go : far, far_p_stars : far, far_stars : far
.import far_numbers : far, far_number_count : far
.importzp small_whimstar, small_hidden
.import p_equipment, p_flags, draw_x, draw_y, view_x, view_y, small_left, set_numbers_off : far
.export draw_shots, draw_stars, draw_effects, draw_numbers

GLYPHS		= ^ROOM_SMALL << 16	; bank of the rooms' tables of signs and digits: for each its tile word, and y << 8 | x of its corner from 1 pixel left of its 8x8 pixels on
GLYPH_STAR	= 22 * 4		; behind both signs with their ten digits: the three stars
AGE_SLIDES	= 72			; the original pushes a number up out of its own 8 pixels from 73 to 80, a row a step. A sprite cannot be cut: it slides
AGE_END		= 77			;	up whole, and goes when less than half of the original's is left
FIRST_NUMBER	= .loword(far_numbers)
HIS_MIDDLE	= 8			; from draw_x, draw_y, the corner of Quote's 16 x 16 pixels

.segment "DRAWCODE"
.a16
.i16

; TO_PIXEL: half pixels, signed -> pixels
.macro TO_PIXEL
	.repeat UNIT_SHIFT - 8
	cmp #$8000
	ror
	.endrepeat
.endmacro
; INTO_41: the table becomes the stack, and DB = $41
.macro INTO_41
	phb
	tsc
	sta <draw_stack
	pea $4141
	plb
	plb
	lda <draw_at
	tcs
.endmacro

; For BEHIND, small.inc. The bits of a clock are read as a number from 1 to 32. First the row for shots_still, then in each row the part of a speed (1/512 pixels) by
; which a shot with this bit is ahead, in half pixels, * 65536: k/6 when its frame without a step was k frames ago
shot_behind:
	.repeat 33, still
	.word 66 * (1 + (still > 1) + (still > 2) + (still > 4) + (still > 8) + (still > 16))
	.endrepeat
	.repeat 6, still
	.repeat 33, bit
	.if bit = 0 || (bit & (bit - 1)) <> 0
	.word 0
	.else
	.word (((still + 6 - (bit > 1) - (bit > 2) - (bit > 4) - (bit > 8) - (bit > 16)) .mod 6) * 256 + 3) / 6
	.endif
	.endrepeat
	.endrepeat

none:	; no shot at all
	rtl

; ---------------------------------------------------------------- trails and shots
; draw_shots: the trails, no more than small_left says, then the shots over them. About 36 cycles when there is none.
; The trails come before shots and Quote, but are less important: in a table that is nearly full they leave them the places that they took in the last frame, and
; MORE_SHOTS more. Out: small_left = what the trails leave for the effects; KEPT_SHOTS, KEPT_COUNT: for the shares of the next frame
draw_shots:
	lda f:far_trail_go
	cmp #FX_LAST
	bcs :++				; there is no trail: on to the shots
	lda f:small_left
	dec
	bmi :++				; 0: the loop asks behind each one, so it would draw one
	sta <draw_small
	lda <draw_last
	pha
	lda <draw_real_floor
	pha
	lda f:KEPT_SHOTS
	sec
	sbc f:KEPT_EFFECTS
	clc
	adc #4 * MORE_SHOTS		; carry is clear: less than a table
	tax
	adc <draw_last
	sta <draw_last
	txa
	adc <draw_real_floor
	bcc :+
	lda #$FFFF			; it was that already: the places are shared out
:
	sta <draw_real_floor
	sta <draw_floor
	jsl trails
	lda <draw_small
	inc
	sta f:small_left		; what they leave is for the effects
	pla
	sta <draw_real_floor
	sta <draw_floor
	pla
	sta <draw_last
:
	lda <draw_at
	sta f:KEPT_SHOTS
	lda f:far_shots_all
	sta f:KEPT_COUNT
	beq none
	ldy #SHOT_HEAD_AT		; its field `next` is the first one
	lda f:small_usual
	bne :+
	INTO_41
	jml small_begin_16
:
	INTO_41
	jml small_begin_8
trails:	; a routine of its own only because the loop goes on until draw_objects_done, which ends with rtl
	lda f:far_trail_link
	tay
	lda f:small_usual
	bne :+
	INTO_41
	jml trails_begin_16
:
	INTO_41
	jml trails_begin_8
no_effects:
	rtl

; ---------------------------------------------------------------- effects
; draw_effects: the effects of the weapons' list, as many as small_left says; words such as LEVEL UP come all the same. None in a room without play.
; In: small_left, which draw_shots has written anew. Out: KEPT_EFFECTS, where the table was when they began
draw_effects:
	lda <draw_at
	sta f:KEPT_EFFECTS
	lda f:small_left
	dec
	sta <draw_small
	lda f:far_fx_go
	cmp #FX_LAST
	bcs no_effects
	lda f:small_fx
	beq no_effects			; a room without play
	sta <draw_fx
	lda f:far_fx_link
	tay
	phb
	tsc
	sta <draw_stack
	pea $4040
	plb
	plb
	lda <draw_at
	tcs
	jml small_effects

; ---------------------------------------------------------------- the stars of the Whimsical Star, 0x4213B0
; PLACE_OF: A = a star's place on the screen in pixels, + its corner's in the 8x8 pixels (low byte of `corner`). Its middle is 4 pixels further
.macro PLACE_OF at, camera, offset, corner
	lda f:at
	and #.loword(-2 * HALF_PIXEL)
	sec
	sbc <camera
	TO_PIXEL
	clc
	adc #.loword(-(offset) - 4)
	sta <draw_gy
	lda <corner
	and #$00FF
	clc
	adc <draw_gy
.endmacro
; draw_stars: the stars that fly around him with the Whimsical Star, as many as he has (far_p_stars), one draw_sprite for each. None while he is hidden. Changes A, X, Y,
; draw_size, draw_who, draw_before, draw_gy
draw_stars:
	lda f:p_equipment
	and #small_whimstar
	beq @no_star
	lda f:p_flags
	and #small_hidden
	bne @no_star
	lda f:small_glyphs
	bne @has_star
@no_star:
	rtl
@has_star:
	stz <draw_size
	stz <draw_who			; class 0: effects
	.repeat 3, k
	lda f:far_p_stars
	cmp #k + 1
	bcs :+
	rtl
:
	lda f:small_glyphs
	tax
	lda f:GLYPHS + GLYPH_STAR + 4 * k + 2,x
	sta <draw_before
	lda f:GLYPHS + GLYPH_STAR + 4 * k,x
	tay
	PLACE_OF far_stars + 12 * k + 5, draw_cam_y, UP, draw_before + 1
	tax
	PLACE_OF far_stars + 12 * k + 1, draw_cam_x, LEFT + 1, draw_before
	jsl draw_sprite
	.endrepeat
no_stars:
	rtl

; ---------------------------------------------------------------- damage and experience, 0x426430
; GLYPH: one more sign or digit of number Y, 43 cycles. draw_p = the place of the first one
.macro GLYPH at
	lda a:NO_GLYPHS + at,y
	and #$00FF
	asl
	adc <draw_glyphs		; carry stays clear
	tax
	lda f:GLYPHS,x
	pha
	lda f:GLYPHS + 2,x
	adc <draw_p
	.if at
	adc #8 * at
	.endif
	pha
.endmacro
; NUMBER: all of number Y: so many glyphs, one half of the class for all of them, and 8x8 where the room's usual size is 16x16
.macro NUMBER count
	.repeat count, k
	GLYPH k
	.endrepeat
	lda <draw_half
	and #TURN
	ora #WHO_BEHIND			; as the effects: smoke gives way before them
	tsx
	.repeat count, k
	sta f:INFO + 4 * k,x
	.endrepeat
	lda f:small_usual
	bne :+
	tsc
	lsr
	lsr				; carry is set
	adc <draw_bits
	tax
	sep #$20
	.a8
	lda #0
	.repeat count, k		; one entry with each store: see MARKS in draw.inc
	sta f:BITS + k,x
	.endrepeat
	rep #$20
	.a16
:
	jmp next_number
.endmacro
; draw_numbers: all numbers that rise from Quote and from objects, unless the player has switched them off (set_numbers_off). They come last, in front of everything
draw_numbers:
	lda f:far_number_count
	beq no_stars
	lda f:set_numbers_off
	bne no_stars
	lda f:small_glyphs
	beq no_stars
	sta <draw_glyphs
	lda f:far_number_count
	sta <draw_small
	INTO_41
	ldy #FIRST_NUMBER
	bra first_number
numbers_done:
	jml draw_objects_done
number_slides:
	cmp #AGE_END
	bcs next_number
	sbc #AGE_SLIDES - 1		; carry is clear: so many pixels more
	xba
	asl
	eor #$FFFF
	sec
	adc a:NO_UP,y
	bra number_up
next_number:
	dec <draw_small			; were these all of them?
	beq numbers_done
no_number:
	tya
	clc
	adc #NO_SIZE
	cmp #FIRST_NUMBER + NO_MOST * NO_SIZE
	beq numbers_done
	tay
first_number:
	lda a:NO_OWNER,y
	beq no_number
	tax
	lda a:NO_AGE,y
	cmp #AGE_SLIDES + 1
	bcs number_slides
	lda a:NO_UP,y			; in pixels, rounded towards 0 as the original does. Never above 0
number_up:	; A = how far it has risen, 1/512 pixels, never above 0; X = its owner
	clc
	adc #511
	xba
	and #$00FF
	eor #$0080
	sec
	sbc #$0080
	cmp #$8000
	ror
	sta <draw_p
	lda a:NO_COUNT,y		; half its width
	asl
	asl
	sta <draw_gy
	cpx #OWNER_QUOTE
	beq @quote
	lda f:RECORDS + r_y + 1,x
	clc
	sbc <draw_cam_y
	TO_PIXEL
	sta <draw_corner
	lda f:RECORDS + r_x + 1,x
	bra @x
@quote:	; above him as he is drawn: from his place it would stand a pixel beside him now and then while he walks, and on a slope
	lda f:draw_y
	sec
	sbc f:view_y
	clc
	adc #HIS_MIDDLE + UP
	sta <draw_corner
	lda f:draw_x
	sec
	sbc f:view_x
	clc
	adc #.loword(HIS_MIDDLE + LEFT)
	bra @his
@x:
	sec
	sbc <draw_cam_x
	TO_PIXEL
@his:
	sec
	sbc <draw_gy
	clc
	adc #.loword(-LEFT - 1)
	sta <draw_sx			; the first glyph's place on the screen, less 1
	lda <draw_corner
	clc
	adc <draw_p
	clc
	adc #.loword(-UP - 4)
	sta <draw_corner
	; All of it on the screen, and room in the table? A glyph begins up to 8 pixels further on
	cmp #240 - 7
	bcs @edge
	lda <draw_sx
	cmp #SCREEN_W - 4 * 8 - 8
	bcs @edge
	tsx
	cpx <draw_floor
	bcs @room
	tsc				; the places are shared out, or the table is nearly full. Is there room for all its glyphs? draw_sprite asks the same of each
	sec
	sbc <draw_gy			; 4 * how many
	cmp <draw_last
	bcc @edge
@room:	lda <draw_corner
	xba
	ora <draw_sx
	sta <draw_p
	ldx <draw_gy			; 4 * how many
	jmp (numbers_of - 8,x)
@edge:
	jmp number_at_edge
numbers_of:
	.addr number_2, 0, number_3, 0, number_4, 0, number_5
; Here all glyphs of a number are drawn in one go: so many as its name says. draw_p = the place of the first one, S = the table
number_2:
	NUMBER 2
number_3:
	NUMBER 3
number_4:
	NUMBER 4
number_5:
	NUMBER 5

; At an edge, or the table is nearly full: each glyph for itself. Like the effects they take what is left
number_at_edge:
	lda <draw_corner		; any of it on the screen?
	clc
	adc #15
	cmp #SCREEN_H + 15
	bcs @no
	lda <draw_sx
	clc
	adc #5 * 8 + 7
	cmp #SCREEN_W + 5 * 8 + 7
	bcs @no
	tsc				; and a place for one of its glyphs?
	sec
	sbc #4
	cmp <draw_last
	bcs @some
	inc <draw_lost
@no:	jmp next_number
@some:	; draw_sprite takes the table from here, so the stack is the stack again until all glyphs are done
	lda <draw_half
	and #TURN
	ora #WHO_BEHIND
	sta <draw_who
	stz <draw_size
	tsc
	sta <draw_at
	lda <draw_stack
	tcs
	phy
	lda a:NO_COUNT,y
@glyph:
	pha
	lda a:NO_GLYPHS,y
	and #$00FF
	asl
	adc <draw_glyphs
	tax
	iny
	phy
	lda f:GLYPHS,x
	tay
	lda f:GLYPHS + 2,x
	sta <draw_before
	xba
	and #$00FF
	clc
	adc <draw_corner
	tax
	lda <draw_before
	and #$00FF
	clc
	adc <draw_sx
	pha
	lda <draw_sx			; the next one is 8 pixels further on
	clc
	adc #8
	sta <draw_sx
	pla
	jsl draw_sprite
	ply
	pla
	dec
	bne @glyph
	ply
	lda <draw_at
	tcs
	jmp next_number
