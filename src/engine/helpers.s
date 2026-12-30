; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the routines of many types ask for, each once for all: smoke around a place, experience, the angle of a way, a throw, division,
; the kind of a tile, another sprite, the objects of a type, the order of the drawing.
; All of it: A16, X16, DB = 0, any D, called with jsr (from a bank of types through its gate, gates.inc). They change A, X, Y, t_* and the
; h_* of memory.inc unless a line says otherwise, and never o_*, w_1, w_2.
.include "engine.inc"
.segment "ENGINE"
.export spread

.assert UNIT_SHIFT = 9, error, "spread and tile_of are written for 1/512 pixel"

; ---- Smoke around a place. The original's own two functions for a burst with a flash are the weapons' smoke_right and smoke_up; these
; are the loops that it has written out in many routines: for each cloud it draws the way down first and the way across second (its
; compiler worked out the arguments of a call from the last to the first).

; smoke_around: X clouds around new_x, new_y, each up to A pixels beside it and up to Y pixels above or below. Keeps new_x, new_y.
; In the game the pool makes them, with random numbers of its own, and smoke_thrown is the same as smoke_around. In the comparison build they are
; objects: they take places from 256 on and look left, so each draws its own speed in its first step; and smoke_thrown draws a speed up to $600
; upwards and up to $155 to a side before the place of each, as the original does. Nobody sees that speed, but the random numbers are drawn.
; Both also change new_xspeed, new_yspeed, new_dir and new_parent.
.ifdef POOLS
smoke_thrown:
smoke_around:
	stz new_parent			; what all of them begin with
	stz new_xspeed
	stz new_yspeed
	pha
	lda #DIR_LEFT
	sta new_dir
	pla
	jmp pool_burst
.else
smoke_thrown:
	pha
	lda #1
	bra smoke
smoke_around:
	pha
	lda #0
smoke:	sta h_how
	pla
	sta h_range_x
	sty h_range_y
	stx h_count
	txa
	beq @none
	jsr keep_place
	stz new_parent			; what all of them begin with
	stz new_xspeed
	stz new_yspeed
	lda #DIR_LEFT
	sta new_dir
@one:
	lda h_how			; only smoke_thrown draws a speed first
	beq @place
	ldx #.loword(-$600)
	ldy #0
	jsr random_between
	sta new_yspeed
	ldx #.loword(-$155)
	ldy #$155
	jsr random_between
	sta new_xspeed
@place:
	lda h_range_y			; how far down, then how far across
	jsr spread
	clc
	adc h_at_y
	sta new_y
	txa
	adc h_at_y + 2
	sta new_y + 2
	lda h_range_x
	jsr spread
	clc
	adc h_at_x
	sta new_x
	txa
	adc h_at_x + 2
	sta new_x + 2
	lda #TYPE_CLOUD			; also when the list is full: the random numbers are the same
	ldy #LATE_PLACES
	jsr create_object
	dec h_count
	bne @one
	jsr place_back
@none:	rts
.endif

; spread: X:A = random(-A, A) pixels, as a distance of 4 bytes: X the upper half. Changes Y, t_1 to t_3
spread:
	tay
	eor #$FFFF
	inc a
	tax
	jsr random_between
	tay
	asl a
	xba
	and #$00FF			; bits 7 to 14 of it
	cpy #$8000
	bcc :+
	ora #$FF00
:	tax
	tya
	xba
	and #$FF00
	asl a
	rts

; keep_place: h_at_x, h_at_y = new_x, new_y, for who needs that place again after he has made something elsewhere. Keeps X, Y. Changes A alone
keep_place:
	lda new_x
	sta h_at_x
	lda new_x + 2
	sta h_at_x + 2
	lda new_y
	sta h_at_y
	lda new_y + 2
	sta h_at_y + 2
	rts
; place_back: new_x, new_y are again what keep_place has kept. Keeps X, Y. Changes A alone
place_back:
	lda h_at_x
	sta new_x
	lda h_at_x + 2
	sta new_x + 2
	lda h_at_y
	sta new_y
	lda h_at_y + 2
	sta new_y + 2
	rts

; exp_drop: A = experience, left at new_x, new_y in pieces of 20, 5 and 1 (0x46F2B0). What a piece is worth stands in its r_exp. No
; random number is drawn: each piece draws its speed in its first step. Keeps new_x, new_y. Changes new_xspeed,
; new_yspeed, new_dir, new_parent.
exp_drop:
	sta h_count
	stz new_parent			; what all pieces begin with
	stz new_xspeed
	stz new_yspeed
	lda #DIR_LEFT
	sta new_dir
@one:	lda h_count			; the largest piece that is not more than what is left
	beq @done
	ldy #20
	cmp #20
	bcs :+
	ldy #5
	cmp #5
	bcs :+
	ldy #1
:	sty h_1
	sec
	sbc h_1
	sta h_count
	lda #TYPE_EXP
	ldy #LATE_PLACES
	jsr create_object
	bcs @done
	lda h_1
	sta f:RECORDS + r_exp,x
	bra @one
@done:	rts

; ---- The angle of a way (0x4258E0), in 1/256 of a turn: 0 = to the right, 64 = down, 128 = left, 192 = up.
; angle_of: way_x, way_y = the way across and down (target less start), signed, 4 bytes each, up to 2,000,000. Out: A = 0 to 255.
; The original divides the shorter side by the longer one, times 8192, and looks the result up in a table of tangents. So does this: 13
; steps of a division by hand, about 600 cycles for a way below 128 pixels and 1,000 above. No way at all gives 64; the original
; divides by 0 there. Changes way_x, way_y.
a_signs	= h_how
a_ratio	= h_1
angle_of:
	stz a_signs
	lda way_x + 2			; both ways are made larger than 0; a_signs notes which was not: bit 1 across, bit 2 down
	bpl @go_right
	lda #2
	sta a_signs
	lda #0
	sec
	sbc way_x
	sta way_x
	lda #0
	sbc way_x + 2
	sta way_x + 2
@go_right:
	lda way_y + 2
	bpl @go_down
	lda #4
	tsb a_signs
	lda #0
	sec
	sbc way_y
	sta way_y
	lda #0
	sbc way_y + 2
	sta way_y + 2
@go_down:
	; Steep: down is not shorter than across. X = the longer one, Y = the shorter
	ldx #way_y - way_x
	ldy #0
	lda way_y + 2
	cmp way_x + 2
	bne :+
	lda way_y
	cmp way_x
:	bcs @steep
	ldx #0
	ldy #way_y - way_x
	bra @sides
@steep:	inc a_signs			; bit 0
@sides:	lda a:way_x + 2,x		; the longer side: below 128 pixels 16 bits are enough
	bne @far
	lda a:way_x,x
	bne :+
	jmp @none			; no way at all: the ratio stays 0
:	sta h_range_x			; the longer side
	lda a:way_x,y
	cmp h_range_x
	bne :+
	jmp @whole			; both the same: 8192
:	stz a_ratio
	ldy #13
@bit:	asl a
	bcs @take			; beyond 16 bits: more than the longer side for sure
	cmp h_range_x
	bcc @not
@take:	sbc h_range_x			; the carry is set
	sec
@not:	rol a_ratio
	dey
	bne @bit
	jmp @look
@far:	; The same with 32 bits: h_range_x, h_range_y = the longer side, h_count:A the rest
	sta h_range_y
	lda a:way_x,x
	sta h_range_x
	; The original multiplies the shorter side by 8192 in 32 bits. From 512 pixels on that runs over, and it goes on with what is left:
	; the lowest 19 bits of the side, and no ratio at all when the product is below 0. So does this
	lda a:way_x + 2,y
	and #$0007
	sta h_count
	cmp #$0004
	bcc :+
	jmp @none
:	cmp a:way_x + 2,y
	bne @divide			; it ran over: no longer the whole side
	cmp h_range_y
	bne @divide
	lda a:way_x,y
	cmp h_range_x
	bne @divide
	jmp @whole
@divide:
	lda a:way_x,y
	stz a_ratio
	ldy #13
@wide:	asl a
	rol h_count
	tax
	lda h_count
	cmp h_range_y
	bcc @less
	bne @more
	cpx h_range_x
	bcc @less
@more:	txa
	sec
	sbc h_range_x
	tax
	lda h_count
	sbc h_range_y
	sta h_count
	sec
@less:	rol a_ratio			; the carry is clear on the way here from both bcc
	txa
	dey
	bne @wide
	bra @look
@whole:	lda #8192
	sta a_ratio
	bra @look
@none:	stz a_ratio
	ldx #0
	bra @found
@look:	; How many of the first 32 tangents are below the ratio: a search in halves, the table rises
	ldx #0
	.repeat 5, STEP
	lda f:tangent + 2 * ((16 >> STEP) - 1),x
	cmp a_ratio
	bcs :+
	txa
	adc #2 * (16 >> STEP)		; the carry is clear
	tax
:
	.endrepeat
	lda f:tangent,x
	cmp a_ratio
	bcs @found
	inx
	inx
@found:	txa
	lsr a
	lsr a_signs			; steep
	bcc :+
	eor #$FFFF
	sec
	adc #$40
:	lsr a_signs			; to the left
	bcc :+
	eor #$FFFF
	sec
	adc #$80
:	lsr a_signs			; upwards
	bcc :+
	eor #$FFFF
	inc a
:	and #$00FF
	rts

; angle_to_player: the same for the way from new_x, new_y to Quote's middle. Keeps new_x, new_y.
angle_to_player:
	lda p_x
	sec
	sbc new_x
	sta way_x
	lda p_x + 2
	sbc new_x + 2
	sta way_x + 2
	lda p_y
	sec
	sbc new_y
	sta way_y
	lda p_y + 2
	sbc new_y + 2
	sta way_y + 2
	jmp angle_of

; object_throw: object X flies at the angle A with the speed w_1 (not negative; SPEED(n) of the original's): the original's
; xspeed = cos * speed / 512 and the same with sin, both rounded towards 0. Keeps X.
object_throw:
	phx
	pha
	jsr cosine_times
	tay
	pla
	plx
	phx
	pha
	tya
	sta f:RECORDS + r_xspeed,x
	pla
	jsr sine_times
	plx
	sta f:RECORDS + r_yspeed,x
	rts

; divide: A / X, both from 0 to 32767, X not 0. Out: A = the quotient, Y = the remainder. Keeps X. 53 to 55 cycles with the call,
; measured. The arithmetic unit multiplies again afterwards.
divide:
	ldy #1
	sty MATH_MODE
	sta FACTOR_1
	stx FACTOR_2
	nop				; 5 cycles until it is there
	nop
	ldy REMAINDER
	lda QUOTIENT
	stz MATH_MODE
	rts

; tile_kind: A = the attribute of the tile in column X, row Y; 0 outside of the room (0x4139A0). Keeps Y. Changes X, t_1.
tile_kind:
	cpx map_width
	bcs @none
	cpy map_height
	bcs @none
	stx t_1
	tya
	asl a
	tax
	lda f:ROW_START + 4,x
	clc
	adc t_1
	tax
	lda f:WALL_MAP,x
	and #$00FF
	rts
@none:	lda #0
	rts

; tile_of: the column or row of a place: A = its low word, X = its high word (x or y in 1/512 pixel). Out: A = (place + 8 pixels) / 16
; pixels, as the original rounds it. Keeps Y. Changes X, t_1.
tile_of:
	clc
	adc #TILE / 2
	bcc :+
	inx
:	.repeat TILE_SHIFT - 8
	lsr a
	.endrepeat
	xba
	and #$00FF
	sta t_1
	txa
	.repeat 16 - TILE_SHIFT
	asl a
	.endrepeat
	ora t_1
	rts

; ---- Pictures

; object_sprite: object X shows the sprite A (NXEngine's number) from now on: its frames count from that sprite's first picture. When the
; room has no pictures of it the object is not drawn. Keeps X. The sprites of a type stand in the head of its file (SPRITES).
object_sprite:
	asl a
	tay
	ENTER_LISTS
	tya
	sta a:REC + r_pics,x
	stz a:REC + r_pic,x
	jsr find_pictures
	beq @none
	jsr seen			; one that rested out of sight comes back into the chain
	lda a:REC + r_behind,x		; had it no picture before? Then it gets its place among those that are drawn
	cmp #NOT_DRAWN
	bne @done
	lda a:REC + r_prev,x
	tay
	jsr show_behind
@done:	LEAVE_LISTS
	rts
@none:	jsr hide_here
	LEAVE_LISTS
	rts

; object_to_front: object X is drawn in front of all others that are drawn now.
; object_to_back: behind all others. The order in which the objects act stays as it is. Keep X.
object_to_front:
	ENTER_LISTS
	jsr seen
	lda a:REC + r_behind,x
	cmp #NOT_DRAWN
	beq @done
	jsr hide_here
	ldy a:REC + r_behind		; record 0: the last one that is drawn
	jsr show_behind
@done:	LEAVE_LISTS
	rts
object_to_back:
	ENTER_LISTS
	jsr seen
	lda a:REC + r_behind,x
	cmp #NOT_DRAWN
	beq @done
	jsr hide_here
	ldy #0
	jsr show_behind
@done:	LEAVE_LISTS
	rts

; object_cut: only a part of object X's picture is seen, as its e_own_10 says. In every step that changes it, and
; once more is no harm. It is in the list until the drawing finds 0 there, or the object gone. A fifth at the same time is shown whole. Keeps X.
; Changes A.
object_cut:
	txa
	sta f:CUT_ANY
	.repeat CUTS_MOST, k
	cmp f:CUT_LIST + 2 * k
	beq @known
	.endrepeat
	.repeat CUTS_MOST, k
	lda f:CUT_LIST + 2 * k
	bne :+
	txa
	sta f:CUT_LIST + 2 * k
	rts
:
	.endrepeat
@known:	rts

; ---- The other objects

; type_first: X = handle of the first living object of type A, C = 0; none: X = 0, C = 1. type_next: the next one behind X.
; 17 cycles for each object that is looked at. Keep A, Y.
type_first:
	ldx #0
type_next:
	sta t_1
@next:	lda f:RECORDS + r_next,x
	tax
	beq @none
	lda f:RECORDS + r_type,x
	cmp t_1
	bne @next
	clc
	rts
@none:	lda t_1
	sec
	rts

; type_count: A = how many living objects of type A there are; Z says whether none. Changes X, Y.
type_count:
	ldy #0
	jsr type_first
	bcs @done
@one:	iny
	jsr type_next
	bcc @one
@done:	tya
	rts

; type_delete: all living objects of type A are gone, without smoke or sound, and small things of the pool, too. Changes everything.
type_delete:
.ifdef POOLS
	jsr pool_delete			; those of the pool, when it is one of its types
.endif
	jsr type_first
	bcs @done
@one:	pha
	jsr object_delete
	pla
	jsr type_next
	bcc @one
@done:	rts

.segment "ENGINE_DATA"
tangent:	.incbin "tan.bin"		; 8192 * tangent of the first 33 angles (make_kinds.py)
