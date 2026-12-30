; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Shots against objects (0x471D50) and against the parts of a boss (0x472950). The marks answer for each object which of the 64 shots are in
; its column and its row; only those are compared. shots.s explains the marks; src/engine/pass.s makes the list of the engine's walk.
;
; SA-1, A and X 16 bits, DB = 0, the window shows SHOT_BLOCK. D = WL in here. Whoever calls has 0, and gets it back; what is called from here has WL,
; only object_dies and object_dies_soon have 0. A, X and Y are lost unless a line says otherwise. A shot is its address in Y, an object its handle in
; X. A hit changes both at once, so the next pair already meets what the last one left.
.include "shot.inc"
.segment "ENGINE"

.macro HVAR name, size
	name = HVAR_AT
	HVAR_AT .set HVAR_AT + (size)
.endmacro
HVAR_AT .set 0
HVAR h_object, 2		; the object that is asked: its handle
HVAR h_bits, 2			; its r_bits
HVAR h_ox, 4			; its place
HVAR h_oy, 4
HVAR h_back, 2			; its box to each side, up and down. In half pixels when h_vast is set
HVAR h_top, 2
HVAR h_bottom, 2
HVAR h_column, 2		; part_big: its own column and row of the marks
HVAR h_line, 2
HVAR h_masks, 8			; the shots that are near it, a bit for each
HVAR h_base, 2			; address of the first shot of a word, and what the lists need
HVAR h_rest, 2			; the bits that are left of a word, and what the lists need
HVAR h_killed, 2		; not 0: a hit has killed it
HVAR h_vast, 2			; not 0: its box is in half pixels, and the comparison is good over any distance (some_big)
HVAR h_dx, 4			; distance, reach
HVAR h_dy, 4
HVAR h_shake, 2
HVAR h_boss, 2			; 1: it is a part of a boss
HVAR h_part, 2			; which box of the shot (overlaps); the part whose life it is (boss_hit)
HVAR h_columns, 4		; the columns and the rows beside its own
HVAR h_lines, 4
HVAR h_there, 2			; not 0: all of the object is in h_*, not only its x
HVAR h_low, 2			; the lowest place in near_list with one that rests
.assert WL + HVAR_AT <= near_list, error

HIT_BITS	= BIT_SHOOTABLE | BIT_STOPS_SHOTS
.assert BIT_SHOOTABLE < $100, error

.macro NEGATE
	eor #$FFFF
	inc a
.endmacro
; `some` for each word of h_masks that is not 0, all four or only the first `words`. `some` gets A = the bits, X = the address of
; the first shot of the word
.macro EACH_MASK some, words
	.ifnblank words
	.repeat words, W
	lda <h_masks + 2 * W
	.if words > 1
	beq :+
	.endif
	ldx #SHOT_AT + W * 16 * SHOT_SIZE
	jsr some
:
	.endrepeat
	.else
	.repeat 4, W
	lda <h_masks + 2 * W
	beq :+
	ldx #SHOT_AT + W * 16 * SHOT_SIZE
	jsr some
:
	.endrepeat
	.endif
.endmacro

; object_kill: object X dies in this step, when the shots meet the objects: the original's flag 8 in "alive", which some types set
; themselves. Keeps X. Changes A
object_kill:
	lda f:RECORDS + r_bits,x
	ora #BIT_KILLED
	sta f:RECORDS + r_bits,x
	lda #1
	sta f:$41E000 + objects_killed - WINDOW
	rts

; The walk over the objects, for shots in `words` words. An object that cannot be hit: 26 cycles, one that no shot is near to in x: 49, 55 or 67.
; What cannot be hit comes first: in the rooms with many enemies that is 4 of 10 objects, and the clouds and drops of a fight lie where the shots are.
.macro OBJECTS words, vast
	.local @next, @near, @end, @all
	ldx #0
@next:	lda f:RECORDS + r_next,x
	tax
	beq @end
	lda f:RECORDS + r_bits,x
	and #HIT_BITS
	beq @next
	.if vast
	lda f:RECORDS + r_shape,x
	and #SHAPE_VAST
	bne @all
	.endif
	lda f:RECORDS + r_x + 1,x
	and #MARK_CELLS
	tay
	lda a:MARKS_X,y
	.repeat words - 1, W
	ora a:MARKS_X + 2 * W + 2,y
	.endrepeat
	beq @next
	.if words = 1
	sta <h_masks
	lda f:RECORDS + r_y + 1,x
	and #MARK_CELLS
	tay
	lda a:MARKS_Y,y
	and <h_masks
	beq @next
	sta <h_masks
	stx <h_object
	.else
	stx <h_object
	lda f:RECORDS + r_y + 1,x
	and #MARK_CELLS
	tax
	.repeat words, W
	lda a:MARKS_X + 2 * W,y
	and a:MARKS_Y + 2 * W,x
	sta <h_masks + 2 * W
	.endrepeat
	.repeat words - 1, W
	ora <h_masks + 2 * W
	.endrepeat
	bne @near
	ldx <h_object
	bra @next
@near:	ldx <h_object
	.endif
	jsr .ident(.concat("object_found_", .string(words)))
	ldx <h_object
	bra @next
	.if vast
@all:	stx <h_object
	jsr object_near
	ldx <h_object
	bra @next
	.endif
@end:
.endmacro

CHAIN_LEARNS	= 8			; so many of those that rest find their place in the chain in one step: at most 1,500 cycles
; shots_vs_objects: every shot that lives against every object that can be hit, object by object in the order of their list, as the original does it.
; Of the walks for that the cheapest one that knows enough is taken: over the few that the engine's walk has noted (shots_few), over all objects with the
; shots of the first 16, 32 or 64 places, or `killing`, when object_kill was called.
; In:      D = 0. Out: D = 0, objects_killed = 0; shots_few = 0 when the engine's list was used.
shots_vs_objects:
	lda #WL
	tcd
	stz <h_boss
	stz <h_vast
	stz <h_killed
	stz <h_masks + 2
	stz <h_masks + 4
	stz <h_masks + 6
	lda a:objects_killed
	beq @none_killed
	jmp killing
@none_killed:
	lda wide_objects
	and #SHAPE_VAST
	beq @none_vast
	jmp @vast
@none_vast:
	lda a:shots_used + 4
	ora a:shots_used + 6
	beq @first_32
	jmp @many
@first_32:
	lda a:shots_used + 2
	beq @first_16
	jmp @two
@first_16:
	lda a:shots_few
	cmp #SHOTS_NOTED
	beq @noted
@one:	OBJECTS 1, 0
	jmp done
@noted:	stz a:shots_few			; the engine's walk has found the objects that some shots are near to, and which. The same shots, but for those that
	ldx rest_hits			;	are gone since: a mark that is new or moves would have left 0 in shots_few
	bne @some
@go:	ldx near_end
	stz a:near_list,x		; the end of it
	ldy #0
	jmp noted_one
; Those that rest and can be hit were not in that walk: 35 cycles for each. One that a shot is near to has to be hit in its place among the others,
; which stand in the order of the list, as the original's order is. They gather at the upper end of near_list, the later in the list the higher; the
; chain begins with who rested last, so most come in that order already: 60 cycles for one. Behind the chain the two are made one
@column:
	sta <h_masks
	lda f:RECORDS + r_y + 1,x
	and #MARK_CELLS
	tay
	lda a:MARKS_Y,y
	and <h_masks
	beq @next
	sta <h_masks
	stx <h_object
	lda f:RECORDS + r_place,x
	sta <h_rest			; with OBJECT_RESTS
	ldy <h_low
@before:
	cpy #NEAR_SPACE
	bcs @here
	ldx a:near_list,y
	lda f:RECORDS + r_place,x
	cmp <h_rest
	bcs @here
	txa
	sta a:near_list - 2,y
	lda a:near_shots,y
	sta a:near_shots - 2,y
	iny
	iny
	bra @before
@here:	ldx <h_object
	txa
	sta a:near_list - 2,y
	lda <h_masks
	sta a:near_shots - 2,y
	lda <h_low
	dec a
	dec a
	sta <h_low
	dec a
	cmp near_end
	bcc @too_many
	dey
	dey
	cpy <h_low
	beq @next			; it comes before all others so far
	jmp @learns
@too_many:
	jmp @one			; the end of the list needs a place, too
@some:	ldy #NEAR_SPACE
	sty <h_low
	ldy #CHAIN_LEARNS
	sty <h_there
@rests:	lda f:RECORDS + r_x + 1,x
	and #MARK_CELLS
	tay
	lda a:MARKS_X,y
	bne @column
@next:	lda f:RECORDS + r_low,x
	tax
	bne @rests
@both:	ldy <h_low
	cpy #NEAR_SPACE
	bcc @some_rest			; else nobody
	jmp @go
@some_rest:
	ldx a:near_list,y
	lda f:RECORDS + r_place,x
	sta <h_rest			; the first one that rests. Who comes behind it goes onto the stack
	pea 0
	lda #$FFFF
	sta <h_part			; the place of the one on top: nobody
	ldy near_end
	beq @resting
@stacks:
	ldx a:near_list - 2,y
	lda f:RECORDS + r_place,x
	ora #OBJECT_RESTS
	cmp <h_rest
	bcc @resting
	sta <h_part
	lda a:near_shots - 2,y
	pha
	phx
	dey
	dey
	bne @stacks
@resting:				; Y = the place to fill, which never comes past h_low
	ldx <h_low
	lda a:near_list,x
	sta a:near_list,y
	lda a:near_shots,x
	sta a:near_shots,y
	iny
	iny
	inx
	inx
	stx <h_low
	cpx #NEAR_SPACE
	bcs @awake
	lda a:near_list,x
	tax
	lda f:RECORDS + r_place,x
	sta <h_rest
@compares:
	lda <h_part
	cmp <h_rest
	bcs @resting
	pla
	sta a:near_list,y
	pla
	sta a:near_shots,y
	iny
	iny
	lda #$FFFF
	sta <h_part
	lda 1,s
	beq @resting
	tax
	lda f:RECORDS + r_place,x
	ora #OBJECT_RESTS
	sta <h_part
	bra @compares
@put:	sta a:near_list,y
	pla
	sta a:near_shots,y
	iny
	iny
@awake:	pla
	bne @put
	sty near_end
	jmp @go
@learns:				; It does not, and each one behind it cost 48 cycles. So the chain learns the order: who rests stays, and is found again in the next step
	lda <h_there
	beq @goes_on
	dec <h_there
	lda a:near_list - 2,y
	sta <h_base
	jsr rests_earlier
	tax
	beq @no_more
	jmp @rests
@goes_on:
	jmp @next
@no_more:
	jmp @both
@two:	OBJECTS 2, 0
	jmp done
@many:	OBJECTS 4, 0
	jmp done
@vast:	OBJECTS 4, 1
done:	lda #0
	tcd
	rts
; rests_earlier: object X leaves its place in the chain of those that rest (rest_hits; hit_resting of list.s) and comes in front of object h_base, who is
; somewhere before it. Out: A = the one that stood behind it. Changes X, Y, h_rest, h_part. 165 cycles
rests_earlier:
	lda f:RECORDS + r_low,x
	sta <h_rest
	lda f:RECORDS + r_page,x
	phx
	tax				; it is not the first one
	lda <h_rest
	sta f:RECORDS + r_low,x
	txa
	ldx <h_rest
	beq :+
	sta f:RECORDS + r_page,x
:	ldx <h_base
	lda f:RECORDS + r_page,x
	sta <h_part
	lda 1,s
	sta f:RECORDS + r_page,x
	plx
	lda <h_base
	sta f:RECORDS + r_low,x
	lda <h_part
	sta f:RECORDS + r_page,x
	beq @first
	txa
	ldx <h_part
	sta f:RECORDS + r_low,x
	bra :+
@first:	stx rest_hits
:	lda <h_rest
	rts
; Somebody has killed himself: the same walk, slower. 76 cycles for an object that no shot is near to in x
killing:
	stz a:objects_killed
	ldx #0
@next:	lda f:RECORDS + r_next,x
	tax
	beq @end
	lda f:RECORDS + r_bits,x
	bit #BIT_KILLED
	bne @killed
	and #HIT_BITS
	beq @next
	lda f:RECORDS + r_shape,x
	and #SHAPE_VAST
	bne @near
	lda f:RECORDS + r_x + 1,x
	and #MARK_CELLS
	tay
	lda a:MARKS_X,y
	ora a:MARKS_X + 2,y
	ora a:MARKS_X + 4,y
	ora a:MARKS_X + 6,y
	beq @next
@near:	stx <h_object
	jsr object_near
	ldx <h_object
	lda f:RECORDS + r_bits,x
	bit #BIT_KILLED			; not if a shot has killed it as well
	beq @next
	bra @dies
@killed:
	stx <h_object
	bit #HIT_BITS
	beq @dies
	jsr object_near
	ldx <h_object
	lda f:RECORDS + r_bits,x
	bit #BIT_KILLED
	beq @next
@dies:	and #BIT_SHOOTABLE | BIT_TALK_EVENT
	cmp #BIT_SHOOTABLE | BIT_TALK_EVENT
	beq @next
	jsr dies
	ldx <h_object
	bra @next
@end:	lda wide_objects		; one that burst had a vast hit box in this step (BURSTS, object.inc). Without this all walks would go on asking for such a one as long as he
	and #SHAPE_VAST			; is in this room
	beq @over
	stz wide_objects
@shape:	lda f:RECORDS + r_next,x	; X = 0: from the first one on again
	tax
	beq @over
	lda f:RECORDS + r_type,x
	bmi @shape			; gone
	lda f:RECORDS + r_shape,x
	and #SHAPE_VAST | SHAPE_BROAD
	tsb wide_objects
	bra @shape
@over:	jmp done

; Object X = h_object with shots near it, h_masks in `words` words. Most of these shots pass it at some distance in x, so only x is fetched first
.macro FOUND words
	.local @other, @dies
	lda f:RECORDS + r_bits,x
	sta <h_bits
	and #HIT_BITS | BIT_TALK_EVENT
	cmp #BIT_SHOOTABLE
	bne @other
	lda f:RECORDS + r_hit_back,x
	sta <h_back
	lda f:RECORDS + r_x,x
	sta <h_ox
	stz <h_there
	EACH_MASK some_enemy, words
	lda <h_killed
	bne @dies
	rts
@dies:	jmp dies
@other:	jmp object_any
.endmacro
object_found_1:	FOUND 1
object_found_2:	FOUND 2
object_found_4:	FOUND 4

; object_near: object X = h_object: are there any shots near it, and what do they do to it? Changes h_*
object_near:
	jsr masks_of
	bne object_any
nothing_near:
	stz <h_vast
	rts
; Object X = h_object of any kind with shots near it: h_masks
object_any:
	lda f:RECORDS + r_bits,x
	bit #BIT_SHOOTABLE
	beq part_found
	bit #BIT_TALK_EVENT
	bne nothing_near
; The same for a part of a boss, with h_boss = 1. A = its bits
part_found:
	sta <h_bits
	lda f:RECORDS + r_hit_back,x
	sta <h_back
	lda f:RECORDS + r_hit_top,x
	sta <h_top
	lda f:RECORDS + r_hit_bottom,x
	sta <h_bottom
; part_place: h_bits, the box and h_vast are set. The place, then all shots of h_masks by the kind of the object. Out: h_vast = 0
part_place:
	lda #1
	sta <h_there
	lda f:RECORDS + r_x,x
	sta <h_ox
	lda f:RECORDS + r_x + 2,x
	sta <h_ox + 2
	lda f:RECORDS + r_y,x
	sta <h_oy
	lda f:RECORDS + r_y + 2,x
	sta <h_oy + 2
	lda <h_vast
	beq @small
	EACH_MASK some_big
	stz <h_vast
	jmp @done
@small:	lda <h_bits
	and #HIT_BITS
	cmp #BIT_SHOOTABLE
	bcc @blocks
	bne @wide			; both: either box of the shot will do
	EACH_MASK some_enemy
	bra @done
@blocks:
	EACH_MASK some_block
	bra @done
@wide:	EACH_MASK some_wide
@done:	lda <h_killed
	bne dies
	rts
; dies: object h_object is at its end. Out: D = WL, h_killed = 0, the window shows SHOT_BLOCK.
dies:	stz <h_killed
	ldx <h_object
	lda #0
	tcd
	.ifdef ENDS_LATER		; the half of it that nobody sees waits until this frame has been handed over (drops.s)
	jsr object_dies_soon
	.else
	jsr object_dies
	.endif
	lda #SHOT_BLOCK			; whatever that called
	sta BMAP
	lda #WL
	tcd
	rts

; masks_of: h_masks = the shots near object X = h_object, Z = 1: none. Keeps X. h_vast = 1 if it is too large for the marks and for 16 bits: every
; shot is asked
masks_of:
	lda f:RECORDS + r_shape,x
	and #SHAPE_VAST
	bne @vast
	lda f:RECORDS + r_x + 1,x
	and #MARK_CELLS
	tay
	lda f:RECORDS + r_y + 1,x
	and #MARK_CELLS
	tax
	.repeat 4, W
	lda a:MARKS_X + 2 * W,y
	and a:MARKS_Y + 2 * W,x
	sta <h_masks + 2 * W
	.endrepeat
	bra @any
@vast:	inc <h_vast
	.repeat 4, W
	lda a:shots_used + 2 * W
	sta <h_masks + 2 * W
	.endrepeat
@any:	ldx <h_object
	lda <h_masks
	ora <h_masks + 2
	ora <h_masks + 4
	ora <h_masks + 6
	rts

; The shots of mask A, from the lowest on, X = address of its first one: Y = each of them. 43 cycles for one
.macro SHOTS_OF_MASK pair
	.local @one, @upper, @shot
	stx <h_base
@one:	sta <h_rest
	and #$00FF
	beq @upper
	tay
	lda a:low_near - 1,y		; its number * 256
	and #$FF00
@shot:	lsr a
	lsr a
	adc <h_base
	tay
	pair
	lda <h_rest
	dec a
	and <h_rest			; without its lowest bit
	bne @one
	rts
@upper:	lda <h_rest + 1
	and #$00FF
	tay
	lda a:low_near - 1,y
	and #$FF00
	ora #$0800
	bra @shot
.endmacro
; PAIR and the others compare the lower 16 bits, and those come back every 128 pixels. So it touches only when it is less than 64 pixels away in x and in y.
; Of what is further away only a shot of type 44 can still touch it (far_pair)
.macro SURE_PAIR half_x
	.local @far, @no
	lda <h_ox + 1
	sec
	sbc a:sh_x + 1,y
	clc
	adc #128
	cmp #256
	bcs @far
	lda <h_oy + 1
	sec
	sbc a:sh_y + 1,y
	clc
	adc #128
	cmp #256
	bcs @far
	jsr touches
	bra @no
@far:	.if half_x = sh_enemy_x
	jsr far_pair
	.endif
@no:
.endmacro
; Does shot Y touch the object in h_*? First x, as most of them are out there. 16 bits are enough for what stands so near
.macro PAIR half_x, half_y
	.local @no, @below, @sure
	lda <h_ox
	sec
	sbc a:sh_x,y
	bpl :+
	NEGATE
:	sec
	sbc <h_back
	bmi :+
	cmp a:half_x,y
	bcs @no
:	lda <h_oy
	sec
	sbc a:sh_y,y
	bmi @below
	sec				; the lower 16 bits alone may have borrowed
	sbc <h_top
	bmi @sure
	cmp a:half_y,y
	bcs @no
	bra @sure
@below:	NEGATE
	sec
	sbc <h_bottom
	bmi @sure
	cmp a:half_y,y
	bcs @no
@sure:	SURE_PAIR half_x
@no:
.endmacro
.macro BLOCK_PAIR
	PAIR sh_block_x, sh_block_y
.endmacro
.macro WIDE_PAIR
	jsr wide_near
.endmacro
; Goes to `apart` when the box of shot Y does not reach the object in h_*, as PAIR asks it. Else on
.macro NEAR_PAIR half_x, half_y, apart
	.local @below, @sure, @no
	lda <h_ox
	sec
	sbc a:sh_x,y
	bpl :+
	NEGATE
:	sec
	sbc <h_back
	bmi :+
	cmp a:half_x,y
	bcs @no
:	lda <h_oy
	sec
	sbc a:sh_y,y
	bmi @below
	sec
	sbc <h_top
	bmi @sure
	cmp a:half_y,y
	bcc @sure
@no:	jmp apart
@below:	NEGATE
	sec
	sbc <h_bottom
	bmi @sure
	cmp a:half_y,y
	bcs @no
@sure:
.endmacro
; Shot Y and something whose sides are whole half pixels (h_vast): on to `apart` when they do not touch along x or y. `there`, `here`: the two places;
; `after`, `before`: its sides where it is right of the shot or below, and where it is not; `half`: half the shot's box, a whole number of half pixels, too.
; As distance and reach do it, but in line: 45 to 75 cycles instead of 150 to 290. A Spur has more than twenty shots in the air, all beside Monster X's
; four large parts: with those two his fight would take 99.7 % of a frame
.macro BIG_SIDE there, here, after, before, half, apart
	.local @before, @reach, @apart, @far, @near
	sep #$20
	lda <there
	cmp a:here,y			; what the lower bytes borrow
	rep #$20
	lda <there + 1
	sbc a:here + 1,y		; in half pixels, rounded down
	bmi @before
	sec
	sbc <after
	bra @reach
@before:
	sep #$20			; the other way round, so that it is rounded down again
	lda a:here,y
	cmp <there
	rep #$20
	lda a:here + 1,y
	sbc <there + 1
	sec
	sbc <before
@reach:	bmi @near
	bit #$FF00
	bne @far
	xba
	cmp a:half,y
	bcc @near
@apart:	jmp apart
@far:	cmp #3200			; type 44 reaches everything within 1600 pixels
	bcs @apart
	lda a:half,y
	inc a
	bne @apart
@near:
.endmacro
.macro BIG_PAIR
	jsr big_pair
.endmacro
; For enemies the loop is written out: one place for each bit, 14 cycles around a pair instead of 43, and 5 for a shot that is not near. In
; the game the shots stand in the first places, so few of those come before them. X = address of the first of the 16
.macro ENEMY_BIT n
	.local @no, @next, @below, @sure
	lsr a
	bcc @next
	sta <h_rest
	lda <h_ox
	sbc a:sh_x + (n) * SHOT_SIZE,y	; C is set
	bpl :+
	NEGATE
:	sec				; the lower 16 bits alone may have borrowed
	sbc <h_back
	bmi :+
	cmp a:sh_enemy_x + (n) * SHOT_SIZE,y
	bcs @no
:	lda <h_there
	bne :+
	jsr the_rest
:	lda <h_oy
	sec
	sbc a:sh_y + (n) * SHOT_SIZE,y
	bmi @below
	sec
	sbc <h_top
	bmi @sure
	cmp a:sh_enemy_y + (n) * SHOT_SIZE,y
	bcs @no
	bra @sure
@below:	NEGATE
	sec
	sbc <h_bottom
	bmi @sure
	cmp a:sh_enemy_y + (n) * SHOT_SIZE,y
	bcs @no
@sure:	lda #(n) * SHOT_SIZE
	jsr enemy_sure
@no:	lda <h_rest
	bne @next
	rts
@next:
.endmacro
; some_enemy: the shots of mask A, not 0, X = address of the first of the 16, against the object in h_*, with their boxes for enemies
some_enemy:
	stx <h_base
	txy
	bit #$00FF
	bne :+
	xba
	jmp some_upper
:	.repeat 8, N
	ENEMY_BIT N
	.endrepeat
some_upper:
	.repeat 8, N
	ENEMY_BIT N + 8
	.endrepeat
	rts
the_rest:				; of object h_object, now that a shot is near in x. Keeps Y
	inc <h_there
	ldx <h_object
	lda f:RECORDS + r_x + 2,x
	sta <h_ox + 2
	lda f:RECORDS + r_y,x
	sta <h_oy
	lda f:RECORDS + r_y + 2,x
	sta <h_oy + 2
	lda f:RECORDS + r_hit_top,x
	sta <h_top
	lda f:RECORDS + r_hit_bottom,x
	sta <h_bottom
	rts
; enemy_sure: ENEMY_BIT has found a shot: A = its distance from the first one. Out: Y = h_base
enemy_sure:
	clc
	adc <h_base
	tay
	SURE_PAIR sh_enemy_x
	ldy <h_base
	rts
; The noted objects, one after the other: Y = where in near_list. All in line, as this runs in nearly every step with a shot: 60 cycles around the
; pairs of an object and 12 around a pair, 5 for a place without a near shot before the last one
.macro NOTED_BIT n
	.local @no, @next, @below, @sure
	SHOT .set SHOT_AT + (n) * SHOT_SIZE
	lsr a
	bcc @next
	sta <h_rest
	lda <h_ox
	sbc a:SHOT + sh_x		; C is set
	bpl :+
	NEGATE
:	sec				; the lower 16 bits alone may have borrowed
	sbc <h_back
	bmi :+
	cmp a:SHOT + sh_enemy_x
	bcs @no
:	lda <h_there
	bne :+
	jsr the_rest
:	lda <h_oy
	sec
	sbc a:SHOT + sh_y
	bmi @below
	sec
	sbc <h_top
	bmi @sure
	cmp a:SHOT + sh_enemy_y
	bcs @no
	bra @sure
@below:	NEGATE
	sec
	sbc <h_bottom
	bmi @sure
	cmp a:SHOT + sh_enemy_y
	bcs @no
@sure:	sty <h_base
	ldy #SHOT
	jsr noted_sure
@no:	lda <h_rest
	bne @next
	jmp noted_next
@next:
.endmacro
noted_other:				; something that blocks shots, or that they may not hit
	lda <h_rest
	sta <h_masks
	phy
	jsr object_any
	ply
	bra noted_one
noted_dies:
	phy
	jsr dies
	ply
	bra noted_one
noted_next:
	lda <h_killed
	bne noted_dies
noted_one:
	ldx a:near_list,y
	beq noted_end
	lda a:near_shots,y
	iny
	iny
	and a:shots_used
	beq noted_one
	sta <h_rest
	stx <h_object
	lda f:RECORDS + r_bits,x
	sta <h_bits
	and #HIT_BITS | BIT_TALK_EVENT
	cmp #BIT_SHOOTABLE
	bne noted_other
	lda f:RECORDS + r_hit_back,x
	sta <h_back
	lda f:RECORDS + r_x,x
	sta <h_ox
	stz <h_there
	lda <h_rest
	bit #$00FF
	bne :+
	xba
	jmp noted_upper
noted_end:
	jmp done
:	.repeat 8, N
	NOTED_BIT N
	.endrepeat
noted_upper:
	.repeat 8, N
	NOTED_BIT N + 8
	.endrepeat
	jmp noted_next
; noted_sure: shot Y and the object are near by the numbers that were noted: compared exactly, and it hits when they meet. Out: Y = h_base.
; Changes what `touches` and far_pair change
noted_sure:
	SURE_PAIR sh_enemy_x
	ldy <h_base
	rts

; Either box of shot Y will do. wide_pair does the same over any distance, but this is a shot of the marks: 100 cycles instead of 600, and Ballos' eyes and
; the parts of others are asked for each shot in the air
wide_near:
	NEAR_PAIR sh_enemy_x, sh_enemy_y, @block
	SURE_PAIR sh_enemy_x
	rts
@block:	NEAR_PAIR sh_block_x, sh_block_y, @out
	SURE_PAIR sh_block_x
@out:	rts

some_block:	SHOTS_OF_MASK BLOCK_PAIR
some_wide:	SHOTS_OF_MASK WIDE_PAIR
some_big:	SHOTS_OF_MASK BIG_PAIR

; far_pair: shot Y is more than 64 pixels away from the object: only type 44 can reach it. Keeps Y
far_pair:
	lda a:sh_enemy_x,y
	inc a
	beq wide_pair			; type 44 reaches everything within 1600 pixels
	rts
; wide_pair: compares in half pixels, over any distance. Sizes of such objects are whole numbers there, so it is exact
wide_pair:
	lda <h_bits
	and #BIT_SHOOTABLE
	beq @block
	ldx #sh_enemy_x
	jsr overlaps
	bcc @touches
	lda <h_bits
	and #BIT_STOPS_SHOTS
	beq @out
@block:	ldx #sh_block_x
	jsr overlaps
	bcs @out
@touches:
	jmp touches
@out:	rts
; big_pair: the same for an object whose box is in half pixels already (h_vast)
big_pair:
	lda <h_bits
	and #BIT_SHOOTABLE
	bne :+
	jmp @block
:	BIG_SIDE h_ox, sh_x, h_back, h_back, sh_enemy_x, @shield
	BIG_SIDE h_oy, sh_y, h_top, h_bottom, sh_enemy_y, @shield
	jmp touches
@shield:
	lda <h_bits
	and #BIT_STOPS_SHOTS
	bne @block
	rts
@block:	BIG_SIDE h_ox, sh_x, h_back, h_back, sh_block_x, @out
	BIG_SIDE h_oy, sh_y, h_top, h_bottom, sh_block_y, @out
	jmp touches
@out:	rts
; overlaps: C = 0: the box X (sh_enemy_x or sh_block_x) of shot Y touches the object. Changes A, X, h_part, h_dx, h_dy. Keeps Y
overlaps:
	stx <h_part
	ldx #0
	jsr distance			; h_dx, x
	jsr reach
	bcs @out
	inc <h_part
	inc <h_part
	ldx #4
	jsr distance
	jsr reach
@out:	rts

; distance: X = 0: x, 4: y. A = |object - shot| in half pixels, C = 1: the object is right of it or below. h_dy = X. Changes h_dx. Keeps X, Y
distance:
	stx <h_dy
	lda <h_ox,x
	sec
	sbc a:sh_x,y
	sta <h_dx
	lda <h_ox + 2,x
	pha
	txa
	bne @is_y
	pla
	sbc a:sh_x + 2,y
	bra @sign
@is_y:
	; y: what was taken above was x
	pla
	pha
	lda <h_oy
	sec
	sbc a:sh_y,y
	sta <h_dx
	pla
	sbc a:sh_y + 2,y
@sign:	sta <h_dx + 2
	bpl @plus
	lda #0
	sec
	sbc <h_dx
	sta <h_dx
	lda #0
	sbc <h_dx + 2
	sta <h_dx + 2
	clc
	bra :+
@plus:	sec
:	lda <h_dx + 1
	rts
; reach: C = 0: A is less than the object's side and the shot's half box together. In: C, h_dy from `distance`; h_part = the field of the shot.
; Changes A, X, h_dx. Keeps Y
reach:	pha
	ldx <h_back			; x: both sides are alike
	lda <h_dy
	beq @side_known
	ldx <h_top
	bcs @side_known
	ldx <h_bottom
@side_known:
	txa
	ldx <h_vast
	bne :+
	xba				; as the others keep it: 1/512 pixel
	and #$00FF
:	sta <h_dx
	tyx
	lda <h_part
	stx <h_dx + 2
	clc
	adc <h_dx + 2
	tax
	lda a:0,x			; the shot's half
	cmp #$FFFF
	beq @all
	xba
	and #$00FF
	bra :+
@all:	lda #3200
:	clc
	adc <h_dx
	sta <h_dx
	pla
	cmp <h_dx
	rts

; ---------------------------------------------------------------- it touches
; touches: shot Y touches the object h_object, or the part of a boss when h_boss = 1: damage, sparks, sound, shaking, and one hit less for the shot
; In:      h_bits, h_ox, h_oy.
; Out:     h_killed = 1: this hit has killed the object, and `dies` has to follow. A part of a boss ends in boss_hit itself.
; Changes: A, X, new_x, new_y, w_1, w_2 and what a script's beginning, an event, an effect and a sound change.
; Keeps:   Y, D.
touches:
	lda a:sh_damage,y
	inc a
	bne :+
	rts				; $FFFF: it hits nothing
:
	.if STEPS <> 50
	lda a:sh_bits,y			; not in the frame in which its clock stands still: a shot that hurts step after step does so 50 times a second
	and a:shots_still
	beq :+
	rts
:
	.endif
	lda <h_boss
	beq :+
	jmp boss_hit
:	lda <h_bits
	and #BIT_SHOOTABLE
	bne :+
	jmp shield
:	ldx <h_object
	lda f:RECORDS + r_hp,x
	sec
	sbc a:sh_damage,y
	beq @kills
	bmi @kills
	sta f:RECORDS + r_hp,x
	lda f:RECORDS + r_place,x
	bpl @awake
	phy
	jsr object_wake			; whoever is hit does not rest
	ply
@awake:	lda f:RECORDS + r_shaking,x
	cmp #14
	bcs @shown
	jsr halfway
	jsr sparks
	ldx <h_object
	lda f:RECORDS + r_sounds,x
	and #$00FF
	jsr sound_of
	ldx <h_object
	lda #16
	jsr object_shake
@shown:	jsr damage
	bra one_less
@kills:	lda #0
	sta f:RECORDS + r_hp,x
	jsr damage
	lda p_flags
	bit #PLAYER_ALIVE
	beq @killed
	lda <h_bits
	and #BIT_DEATH_EVENT
	beq @killed
	phy
	ldx <h_object
	lda f:RECORDS + r_event,x
	jsr script_start
	ldx <h_object
	lda f:RECORDS + r_shaking,x
	bne :+				; it shows its number when it has shaken
	txy
	lda #EVENT_SHAKEN
	jsr event_new			; no hit before this one: in this step, as the original's drawing does
:	ply
	bra one_less
@killed:
	lda #1
	sta <h_killed
one_less:	; a shot counts what it has hit
	lda a:sh_hits,y
	dec a
	sta a:sh_hits,y
; shot_hit: what a hit changes for the shot itself. A = hits left, with its sign. Keeps Y. Changes A, X, w_1
shot_hit:
	beq @gone
	bmi @gone
	ldx a:sh_prev,y			; what it does stands in the one before
	lda a:sh_go,x
	and #$FFF8
	cmp #8 * DO_MISSILE_X
	beq @bursts
	cmp #8 * DO_MISSILE_Y
	beq @bursts
	cmp #8 * DO_STAY
	beq @once
	rts
@gone:	lda #8 * DO_GONE
	jmp shot_set_act
@bursts:
	lda a:sh_touch,y
	ora #$8000
	sta a:sh_touch,y
	rts
@once:	lda #8 * DO_STAY_HIT
	jmp shot_set_act

MANY_HITS	= 3		; three sparks cost 500 cycles and 380 each in their first step; ten hits in one step have thirty of them
MOST_HITS	= 8		; and one blast of a missile can hit twenty objects: they may not make a frame late that was short before
SPARK_DRAWS	= 1		; random numbers in a spark's first step (kind_11, effects.s). One that is not made owes it (fx_owed): so the time says how many sparks are seen, and nothing else
HITS_BUSY	= 90000 / 16	; ... which a frame has the time for when the last one was no longer than this: a blast on twenty objects brings 60,000 more with it
HITS_LONG	= 120000 / 16	; ... and behind such a frame every hit has one
; sparks: three of a hit, at new_x, new_y, as in the original. A full room gets one a hit: when 57 % of the frame are used (sh_clock of
; the platform) and behind the first hits of a step when the last frame was long (sh_busy). Behind the eighth there are enough in any case. Keeps Y. Changes A, X
sparks:
	.ifdef FRAME_CLOCK
	ldx a:hits_made
	cpx #MOST_HITS
	bcs @none
	inc a:hits_made
	lda a:FRAME_CLOCK
	bne @one_spark
	lda a:FRAME_BUSY
	cmp #HITS_LONG
	bcs @one_spark
	cpx #MANY_HITS
	bcc @three
	cmp #HITS_BUSY
	bcc @three
@one_spark:
	lda #2 * SPARK_DRAWS
	clc
	adc a:fx_owed
	sta a:fx_owed
	bra @last
@three:	.endif
	lda #EFFECT_HIT
	jmp effect_three
	.ifdef FRAME_CLOCK
@last:	lda #EFFECT_HIT
	ldx #0
	jmp effect_new
@none:	lda #3 * SPARK_DRAWS
	clc
	adc a:fx_owed
	sta a:fx_owed
	rts
	.endif

; damage: what the number over the object will show, if it shows one. Changes A, X. Keeps Y
damage:	lda <h_bits
	bpl :+				; BIT_SHOWS_DAMAGE
	ldx <h_object
	lda f:RECORDS + r_damage_shown,x
	sec
	sbc a:sh_damage,y
	sta f:RECORDS + r_damage_shown,x
:	rts

; sound_of: sound A. Changes A, X. Keeps Y
sound_of:
	phy
	jsr sound_new
	ply
	rts

; halfway: new_x, new_y = halfway between shot Y and the object, rounded towards 0. Changes A
halfway:
	lda <h_ox
	clc
	adc a:sh_x,y
	sta new_x
	lda <h_ox + 2
	adc a:sh_x + 2,y
	cmp #$8000
	bcc :+
	inc new_x			; towards 0
	bne :+
	inc a
:	cmp #$8000
	ror a
	sta new_x + 2
	ror new_x
	lda <h_oy
	clc
	adc a:sh_y,y
	sta new_y
	lda <h_oy + 2
	adc a:sh_y + 2,y
	cmp #$8000
	bcc :+
	inc new_y
	bne :+
	inc a
:	cmp #$8000
	ror a
	sta new_y + 2
	ror new_y
	rts

; shield: the object cannot be hurt: missiles (13 to 15, 28 to 30) burst, the rest ends, except what goes on at a shield. Keeps Y
shield:	lda a:sh_type,y
	cmp #13
	bcc @no
	cmp #16
	bcc @counts
	cmp #28
	bcc @no
	cmp #31
	bcc @counts
@no:	lda a:sh_bits,y
	and #SHOT_PIERCES
	bne @counts
	jsr halfway
	lda #EFFECT_STOP
	ldx #2
	jsr effect_new
	lda #SOUND_SHIELD
	jsr sound_of
	lda #0
	sta a:sh_hits,y
	jmp shot_hit
@counts:
	jmp one_less

; ---------------------------------------------------------------- the parts of a boss
; They are records like those of the objects, BOSS_PARTS of them at boss_records. boss_there = 0: no boss at all.
; shots_vs_boss: in and out D = 0
shots_vs_boss:
	lda boss_there
	bne @somebody
@nobody:
	rts
@somebody:
	lda boss_sleeps			; he waits for the script, and no part of him can be hit
	bne @nobody
	lda #WL
	tcd
	lda #1
	sta <h_boss
	stz <h_vast
	stz <h_killed
	ldx #.loword(boss_records - RECORDS)
@part:	stx <h_object
	lda f:RECORDS + r_type,x
	beq @next
	lda f:RECORDS + r_bits,x
	and #HIT_BITS
	beq @next
	lda f:RECORDS + r_shape,x
	and #SHAPE_VAST
	bne @near
	lda f:RECORDS + r_hit_back,x	; the marks are enough for 24 pixels to each side
	cmp #24 * PIXEL + 1
	bcs @big
	lda f:RECORDS + r_hit_top,x
	cmp #24 * PIXEL + 1
	bcs @big
	lda f:RECORDS + r_hit_bottom,x
	cmp #24 * PIXEL + 1
	bcs @big
@near:	jsr masks_of
	beq @none
	lda f:RECORDS + r_bits,x
	jsr part_found
	bra @next
@none:	stz <h_vast
	bra @next
@big:	jsr part_big
@next:	lda <h_object
	clc
	adc #RECORD_SIZE
	tax
	cmp #.loword(boss_records - RECORDS) + BOSS_PARTS * RECORD_SIZE
	bne @part
	lda #0
	tcd
	rts

; part_big: part X = h_object of up to 56 pixels to each side: the shots of three columns and three rows, compared in half pixels
part_big:
	lda f:RECORDS + r_bits,x
	sta <h_bits
	lda f:RECORDS + r_x + 1,x
	and #MARK_CELLS
	sta <h_column
	sec
	sbc #SLOT_SIZE
	and #MARK_CELLS
	sta <h_columns
	clc
	adc #2 * SLOT_SIZE
	and #MARK_CELLS
	sta <h_columns + 2
	lda f:RECORDS + r_y + 1,x
	and #MARK_CELLS
	sta <h_line
	sec
	sbc #SLOT_SIZE
	and #MARK_CELLS
	sta <h_lines
	clc
	adc #2 * SLOT_SIZE
	and #MARK_CELLS
	sta <h_lines + 2
	.repeat 4, W
	ldy <h_column
	lda a:MARKS_X + 2 * W,y
	ldy <h_columns
	ora a:MARKS_X + 2 * W,y
	ldy <h_columns + 2
	ora a:MARKS_X + 2 * W,y
	sta <h_masks + 2 * W
	beq :+
	ldy <h_line
	lda a:MARKS_Y + 2 * W,y
	ldy <h_lines
	ora a:MARKS_Y + 2 * W,y
	ldy <h_lines + 2
	ora a:MARKS_Y + 2 * W,y
	and <h_masks + 2 * W
	sta <h_masks + 2 * W
:
	.endrepeat
	lda f:RECORDS + r_hit_back,x
	xba
	and #$00FF
	sta <h_back
	lda f:RECORDS + r_hit_top,x
	xba
	and #$00FF
	sta <h_top
	lda f:RECORDS + r_hit_bottom,x
	xba
	and #$00FF
	sta <h_bottom
	inc <h_vast
	jmp part_place

; boss_hit: shot Y touches part h_object. The hit goes to the life of that part, or to that of part 0. Keeps Y. Changes h_part
boss_hit:
	lda <h_bits
	and #BIT_SHOOTABLE
	bne :+
	jmp boss_shield
:	ldx <h_object			; whose life it is
	lda f:RECORDS + r_type,x
	cmp #BOSS_PART_OF_0
	bne :+
	ldx #.loword(boss_records - RECORDS)
:	stx <h_part
	lda f:RECORDS + r_hp,x
	sec
	sbc a:sh_damage,y
	beq @kills
	bmi @kills
	sta f:RECORDS + r_hp,x
	ldx <h_object
	lda f:RECORDS + r_shaking,x
	cmp #14
	bcs @shakes
	jsr at_the_shot
	jsr sparks
	ldx <h_part
	lda f:RECORDS + r_sounds,x
	and #$00FF
	jsr sound_of
@shakes:
	lda #8
	ldx <h_object
	sta f:RECORDS + r_shaking,x
	ldx <h_part
	sta f:RECORDS + r_shaking,x
	lda f:RECORDS + r_damage_shown,x
	sec
	sbc a:sh_damage,y
	sta f:RECORDS + r_damage_shown,x
	bra @counts
@kills:	; it keeps its number as its life, whatever that is good for
	txa
	sec
	sbc #.loword(boss_records - RECORDS)
	asl a
	xba
	and #$00FF
	sta f:RECORDS + r_hp,x
	phy
	lda p_flags
	bit #PLAYER_ALIVE
	beq @dies
	lda f:RECORDS + r_bits,x
	and #BIT_DEATH_EVENT
	beq @dies
	lda f:RECORDS + r_event,x
	jsr script_start
	bra @told
@dies:	lda f:RECORDS + r_sounds,x
	xba
	and #$00FF
	jsr sound_new
	ldx <h_part
	.repeat 2, N
	lda f:RECORDS + r_x + 2 * N,x
	sta new_x + 2 * N
	lda f:RECORDS + r_y + 2 * N,x
	sta new_y + 2 * N
	.endrepeat
	lda f:RECORDS + r_size,x
	beq @quiet
	cmp #4
	bcs @quiet
	asl a
	tay
	lda a:boss_clouds,y
	pha
	lda f:RECORDS + r_exp,x		; the bosses keep there how wide their smoke spreads
	plx
	jsr smoke_right
@quiet:	ldx <h_part
	lda #0
	sta f:RECORDS + r_type,x
@told:	ply
@counts:
	lda a:sh_hits,y
	dec a
	sta a:sh_hits,y
	beq @gone
	bmi @gone
	jmp shot_hit
@gone:	jmp shot_unlink			; at once
; boss_shield: the part cannot be hurt: as `shield`, but a shot that ends is gone at once, and one that goes on at a shield loses no hit
boss_shield:
	lda a:sh_type,y
	cmp #13
	bcc @no
	cmp #16
	bcc @counts
	cmp #28
	bcc @no
	cmp #31
	bcc @counts
@no:	lda a:sh_bits,y
	and #SHOT_PIERCES
	bne @out
	jsr at_the_shot
	lda #EFFECT_STOP
	ldx #2
	jsr effect_new
	lda #SOUND_SHIELD
	jsr sound_of
	jmp shot_unlink
@counts:
	lda a:sh_hits,y
	dec a
	sta a:sh_hits,y
	jmp shot_hit
@out:	rts
; at_the_shot: new_x, new_y = where shot Y is. Changes A
at_the_shot:
	lda a:sh_x,y
	sta new_x
	lda a:sh_x + 2,y
	sta new_x + 2
	lda a:sh_y,y
	sta new_y
	lda a:sh_y + 2,y
	sta new_y + 2
	rts

.segment "NEAR_DATA"
; Clouds of a part that ends, by its size (r_size)
boss_clouds:	.word 0, 4, 8, 16
