; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The object loop: it goes down a chain of objects and jumps into the picture of each one, which is code (pictures.py) and pushes its sprites into the sprite table.
; It has to be in the same bank as the pictures, so every bank of pictures begins with DRAW_LOOP.
;
; What holds everywhere in the loop:
;	A16, X16, D = DRAW_D, DB = $40. Y = the handle of the object that is drawn
;	S lies on the sprite table: it points at the last byte of the next free entry, seen in the window, and goes down. The SA-1's own stack pointer waits in
;	draw_stack, so whoever is called needs it back first, and no interrupt may come
;	a place "in the zone" counts from the zone's upper left corner, not the screen's; a line "turned round" stands in A's upper byte
;	a picture is entered with A = place (line * 256 + x) and carry clear, and comes back to draw_N (one entry) or info_N of its class
;	draw_special is where it goes on behind that when S is below draw_floor: usually to the loop for a full table, else to what a picture at an edge needs
;
; The macros below are for DRAW_LOOP alone, but for NEAR_SHIFT, SIGNED_SHIFT and CUT_LEFT, which small.inc uses too, and SHARED and TURN_PICTURE, which stand
; among the pictures. o_x, o_pic and so on: the fields of the records that this bank reads.
.include "draw.inc"
.include "slots.inc"
.import sprite_service : far, draw_more : far, turn_ask : far
.global turn_tile : far, turn_seen : far	; bank $41

; NEAR_SHIFT: A from 1/2 (1/4) pixels to pixels. What was below 0 is then a large number with bit 15 clear. Carry = the last bit that went out
.macro NEAR_SHIFT
	.repeat ::UNIT_SHIFT - 8
	lsr
	.endrepeat
.endmacro
; SIGNED_SHIFT: the same with its sign: for places that may be far away
.macro SIGNED_SHIFT
	.repeat ::UNIT_SHIFT - 8
	cmp #$8000
	ror
	.endrepeat
.endmacro
; SIGNED: a number that NEAR_SHIFT has made, with its sign again
.macro SIGNED
	.repeat ::UNIT_SHIFT - 8
	asl
	.endrepeat
	SIGNED_SHIFT
.endmacro

BESIDE		= -LEFT + 24			; so far left of the zone an ordinary picture can begin and still be seen
BELOW_0		= $10000 >> (UNIT_SHIFT - 8)	; what NEAR_SHIFT makes of 0 when it comes from below
NEAR_MASK	= $FFFF >> (UNIT_SHIFT - 8)	; the bits that it leaves

; FIND_PICTURE: X, A and r_pic = the picture of object Y, found from its sprite, frame and direction: its row in the room's table. Carry is clear afterwards.
; A frame that its sprite does not have is a picture without a part (`beyond`). Keeps Y
.macro FIND_PICTURE
	.local there, right
	ldx a:.loword(RECORDS) + o_pics,y
	lda a:.loword(RECORDS) + o_frame,y
	cmp f:o_bank - 2,x		; so many it has
	bcc there
	jmp beyond
there:
	asl
	asl
	adc a:.loword(RECORDS) + o_pics,y
	ldx a:.loword(RECORDS) + o_dir,y
	dex				; 1 is left, everything else right, as in the original. The carry stays
	bne right
	inc
	inc
right:
	sta a:.loword(RECORDS) + o_pic,y
	tax
.endmacro

; CUT_LEFT: the entry in front of X = its first word A, which has x below 0. A sprite of 8x8 between -15 and -8 stays in the table
; although nobody sees it; the picture chip does not count it either. Keeps X, changes A, draw_p. X lies on a table's last byte of an entry, as S does:
; two bits go out with 1, so the shift leaves carry set for the sum
.macro CUT_LEFT
	.local hide, done
	sta f:ENTRY,x
	and #$00FF
	cmp #$00F1
	bcc hide
	stx <draw_p
	txa
	lsr
	lsr
	adc <draw_bits			; carry is set
	tax
	sep #$20
	.a8
	lda f:BITS,x
	ora #1
	sta f:BITS,x
	rep #$20
	.a16
	ldx <draw_p
	bra done
hide:
	lda #HIDDEN_Y << 8
	sta f:ENTRY,x
done:
.endmacro

; HELD: A and r_sx (r_sy) = the pixel in the zone where object Y is shown: where it was, until it is 3/4 pixel away from there. draw_held_x is the camera
; less 1/4 pixel for this distance and less 1/2 pixel, so that only for one half of the places the last pixel has to be looked at: 37, 39 (it stays) or 48 cycles.
; Keeps X, Y. The place just before 0 comes as $FFFF and is kept so, 1 more than NEAR_SHIFT makes of it: whoever finds an object beside the zone has to go
; to `rare`, which puts that right. Else the object is one pixel off in the next frame.
.macro HELD where, shown, low, camera
	.local moved, known
	lda a:.loword(RECORDS) + where - 1,y	; its lowest byte, in the upper half
	cmp <low
	lda a:.loword(RECORDS) + where + 1,y
	sbc <camera
	NEAR_SHIFT
	bcs moved
	cmp a:.loword(RECORDS) + shown,y
	beq known			; it is up to 1/2 pixel before the one where it was shown
	dec
moved:
	sta a:.loword(RECORDS) + shown,y
known:
.endmacro

; FAR_PLACES: draw_far_x, draw_far_y = where that begins which is far for the pictures of this bank, seen from the camera. 26 cycles, once for each chain.
; Changes A, keeps X, Y
.macro FAR_PLACES
	lda <draw_cam_x
	clc
	adc #2 * HALF_PIXEL * FAR_RIGHT - 1
	sta <draw_far_x
	lda <draw_cam_y			; that is less 1 already
	clc
	adc #2 * HALF_PIXEL * FAR_BELOW
	sta <draw_far_y
.endmacro
; FAR_RUN: object Y is so far beside the screen, across (o_x) or down (o_y), that no picture of it can be seen. Often the objects behind it in the chain
; are as well, so they are asked in one direction first: 28 cycles for each that is, 38 when its link has flags. Nothing of them changes, so
; one that is held is shown at its next place. Carry is clear at the beginning. At the first one that is near it goes to `object`, or to `flags` with X = the
; link; carry is set then. At the end of the chain it goes to `end`.
.macro FAR_RUN name, where, camera, size, object, flags, end
	.local flagged
	.align 2
name:
	ldx a:.loword(RECORDS) + o_draw,y
	bmi flagged
	txy
	lda a:.loword(RECORDS) + where + 1,y
	sbc <camera
	cmp #.loword(-2 * HALF_PIXEL * (size))
	bcc name
	jmp object
flagged:
	txa
	and #CHAIN_HANDLE
	beq end
	tay
	lda a:.loword(RECORDS) + where + 1,y
	sbc <camera
	cmp #.loword(-2 * HALF_PIXEL * (size))
	bcc name
	jmp flags
.endmacro
; IS_FAR: go on behind it when the place A, in the zone, is not far; else to the run. below, above: FAR_RIGHT and FAR_LEFT, or FAR_BELOW and FAR_ABOVE
.macro IS_FAR below, above, run
	.local near
	cmp #below
	bcc near
	cmp #BELOW_0 - (above)
	bcs near
	jmp run
near:
.endmacro

; LONG_WAY: object Y takes the way for any object at any place, with X = its link's flags
.macro LONG_WAY flags
	tya
	ora #flags
	tax
	jmp rare
.endmacro
; PASSES: object Y is beside the zone and near the screen. Go on when no picture of it can be seen from there, as with most; to `long` when it has to be looked
; at: its picture is large, or not known, or it had no turn yet (UNBORN_ROW). An object that waits for its first turn may be a large one that comes in from
; the side: passed by here it would stay without a picture until its middle is in the zone, and a platform of 64 pixels would be there all at once. The rows up to
; UNBORN_ROW are no pictures, so one comparison asks for both. Carry is clear then. by: x or a, the register that is free
.macro PASSES long, by
	.if .xmatch(by, x)
	ldx a:.loword(RECORDS) + o_pic,y
	cpx #UNBORN_ROW + 1
	bcc long
	cpx <draw_large
	.else
	lda a:.loword(RECORDS) + o_pic,y
	cmp #UNBORN_ROW + 1
	bcc long
	cmp <draw_large
	.endif
	bcs long
.endmacro

; OUT_HELD: an object that is held (flags: its link) and is not in the zone. name_x: A = its place beside the zone, X free, the line is not known yet;
; name_y: A = the line, turned round. Most are not on the screen, or need no care: those are done here, as x_out does it for objects without flags.
.macro OUT_HELD name, flags
	.local left, right, as_it_is, not_here, not_y
	.align 2
.ident(.concat(name, "_y")):
	xba
	IS_FAR FAR_BELOW, FAR_ABOVE, run_y
	inc
	beq not_y			; the same
	PASSES not_y, x
	sec
	jmp next
not_y:
	LONG_WAY flags
	.align 2
.ident(.concat(name, "_x")):
	cmp #BELOW_0 - BESIDE
	bcs left
	cmp #SCREEN_W
	bcc right
	IS_FAR FAR_RIGHT, FAR_LEFT, run_x
	; its line is kept, as if it were on the screen
	HELD o_y, o_sy, draw_low_y, draw_held_y
	bmi not_here			; it was 0 less 1
	PASSES not_here, x
	sec
	jmp next
	.align 2
left:
	ora #$10000 - BELOW_0		; now it is negative
	cmp #.loword(LEFT - NARROW)
	bcc not_here
	ldx a:.loword(RECORDS) + o_pic,y
	beq not_here
	sta <draw_sx
	lda f:o_bank,x
	tax
	lda f:o_bank - 2,x
	bit #NARROW_LEFT
	bne as_it_is
	beq not_here
	.align 2
right:
	cmp #SCREEN_W + LEFT
	bcs not_here
	ldx a:.loword(RECORDS) + o_pic,y
	beq not_here
	sta <draw_sx
	lda f:o_bank,x
	tax
	lda f:o_bank - 2,x
	bit #NARROW_RIGHT
	beq not_here
as_it_is:
	HELD o_y, o_sy, draw_low_y, draw_held_y
	xba
	bne not_here
	clc
	adc <draw_sx			; as in to_picture
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)
not_here:	; the long way. It counts the places again and finds the same ones
	LONG_WAY flags
.endmacro

; TO_PICTURE: A = the line in the zone, draw_sx = the place in it: draw the object, or go to `beside` when the line is not in the zone.
.macro TO_PICTURE beside
	xba
	bne beside
	ora <draw_sx
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)
.endmacro

; PLACE: draw object Y, whose link has no flags, or go to x_out or y_out when its middle is not in the zone. Carry is set.
.macro PLACE
	.local out, away
	lda a:.loword(RECORDS) + o_x + 1,y
	sbc <draw_cam_x
	NEAR_SHIFT
	cmp #ZONE_W
	bcs out
	sta <draw_sx
	lda a:.loword(RECORDS) + o_y + 1,y
	sbc <draw_cam_y			; carry is clear
	NEAR_SHIFT
	xba
	bne away			; the high byte is not 0: outside the zone's 256 lines
	ora <draw_sx
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)
out:
	jmp x_out
away:
	jmp y_out
.endmacro

; IS_NEAR: go to `out` when no picture of object Y, whose place is draw_sx, draw_gy, can reach the screen: an ordinary one is seen only from the zone and from
; BESIDE it, a large one reaches as far as the largest of the room. Keeps X, Y.
.macro IS_NEAR out
	.local large, near
	lda a:.loword(RECORDS) + o_pic,y
	cmp <draw_large
	bcs large
	lda <draw_sx
	clc
	adc #BESIDE
	cmp #SCREEN_W + BESIDE
	bcs out
	lda <draw_gy
	cmp #ZONE_H
	bcs out
	bra near
large:
	LARGE_NEAR out
near:
.endmacro
; LARGE_NEAR: the same for a large one alone. Changes A, draw_corner. The places in draw_sx, draw_gy have their sign
.macro LARGE_NEAR out
	lda f:draw_reach_x
	asl
	adc #SCREEN_W			; carry is clear, here and below
	sta <draw_corner
	lda <draw_sx
	adc #.loword(-LEFT)		; x of the middle on the screen
	clc
	adc f:draw_reach_x
	cmp <draw_corner
	bcs out
	lda f:draw_reach_y
	asl
	adc #SCREEN_H
	sta <draw_corner
	lda <draw_gy
	adc #.loword(-UP)
	clc
	adc f:draw_reach_y
	cmp <draw_corner
	bcs out
.endmacro

; ENOUGH: carry set = there is room for draw_count bytes in the table above draw_last. Keeps X, Y.
.macro ENOUGH
	tsc
	sec
	sbc <draw_count
	cmp <draw_last
.endmacro

; GROUP: X, draw_group = which half of which class object Y belongs to while the places are shared out: 2 * its class, + 16 for the half that stays
; longer. In: A = the word in front of its picture. Keeps Y
.macro GROUP
	.local worse
	and #CLASS_OF
	tax
	tya
	eor <draw_half
	bit #TURN
	beq worse
	txa
	ora #TURN >> 3
	tax
worse:
	stx <draw_group
.endmacro

; MORE: object Y found no place: are there some that were only kept for others (draw_more)? X, draw_group = its half of its class. Carry set = now there is
; room for it, so that who asked begins again with it. Keeps X, Y. The table is the stack, so the call needs the real one
.macro MORE
	stx <draw_group
	tsx
	stx <draw_at
	ldx <draw_stack
	txs
	ldx <draw_group
	jsl draw_more
	ldx <draw_at
	txs
	ldx <draw_group
.endmacro

; LESSER_ASKS: the places are shared out, and an object below ACTOR has found none. Scenery and items may ask (go to `yes`) while there is a place more than those
; that draw_more keeps for actors; effects never. X = its half of its class, carry is set. Keeps X, Y
.macro LESSER_ASKS yes
	.local no
	txa
	and #CLASS_OF
	beq no
	lda <draw_last
	sbc #4 * ACTORS_MORE + 4
	cmp f:MORE_FLOOR
	bcs yes
no:
.endmacro

; DRAWN: where a picture of this class with one entry comes back to; X is free. 111 cycles for each object with one entry, 114 when its class
; is not 0. What the line manager has to know of an entry is the handle and the class.
; marked_N, in front of it: the same for an entry of 8x8 where 16x16 is the usual size (DONE_SMALL). A quarter of all pictures ends so: here once for all of them it
; costs no cycle and saves 34 KB.
.macro DRAWN class, closer
	.local special
	.align 2			; a jump to an odd address costs a cycle more
.ident(.sprintf("marked_%d", class)):
	MARKS 0
	MARK 0
	MARKED
.ident(.sprintf("draw_%d", class)):
	tsx
	tya
	.if class
	ora #class
	.endif
	sta f:INFO,x
	cpx <draw_floor
	bcc special
	ldx a:.loword(RECORDS) + o_draw,y
	bmi closer
	txy
	PLACE
special:
	jmp (DRAW_D + draw_special)
.endmacro

; CLOSER: a link with bit 15: it has flags: an object that is held, or anything else. X = the link, carry is set. In every bank a few times, so that a branch
; reaches it.
; 65 cycles more than for an object without flags when it is held both ways, 43 when only up and down.
.macro CLOSER name
	.local both, rest, both_x, both_y, down_x, down_y
	.align 2
name:
	txa
	eor #CHAIN_CLOSER | HOLD_DOWN
	bit #$007F
	bne both
	tay				; held up and down only: most that stand on a floor
	lda a:.loword(RECORDS) + o_x + 1,y
	sbc <draw_cam_x			; carry is set
	NEAR_SHIFT
	cmp #ZONE_W
	bcs down_x
	sta <draw_sx
	HELD o_y, o_sy, draw_low_y, draw_held_y
	TO_PICTURE down_y
	.align 2
both:
	dec				; without HOLD_ACROSS
	bit #$007F
	bne rest
	tay				; held both ways
	HELD o_x, o_sx, draw_low_x, draw_held_x
	cmp #ZONE_W
	bcs both_x
	sta <draw_sx
	HELD o_y, o_sy, draw_low_y, draw_held_y
	TO_PICTURE both_y
rest:
	jmp closer_rest
	.align 2
both_x:
	bmi rest			; it was 0 less 1
	jmp both_out_x
both_y:
	jmp both_out_y
down_x:
	jmp down_out_x
down_y:
	jmp down_out_y
.endmacro

; CAREFUL_LOOP: the loop when the places are shared out, or when the table is nearly full: before an object is drawn it is asked how many entries it needs.
; What is not simply in the zone goes to `rare`. An object with one entry: 205 cycles, 65 when it is beside the screen, 165 when nothing is left for it.
; shared_begin is where draw_objects comes in, shared_next where a picture comes back to (draw_next, draw_special). draw_left = what each half of each class may
; still have, draw_asked = that and what it did not get: the next frame shares by it.
.macro CAREFUL_LOOP
	.local edge_right, edge_left, edge, held_left, held_edge, edge_y, cut_right, cut_left, cut, whole, edge_rare, edge_none, none_known, none_low, none_ask
	.local flags, both, rest, object, place, known, new, again, look_up, exact, fits, worse, none, none_better, out, away, out_held, away_held, no_flags, held, last, ordinary, run_across, run_down, last_one, slow, held_rare
shared_next:
	ldx a:.loword(RECORDS) + o_draw,y
	bpl @no_flags_set
	jmp flags
@no_flags_set:
	txy
object:
	lda a:.loword(RECORDS) + o_x + 1,y
	sec
	sbc <draw_cam_x
	NEAR_SHIFT
	cmp #ZONE_W
	bcs out
	sta <draw_sx
	lda a:.loword(RECORDS) + o_y + 1,y
	sbc <draw_cam_y			; carry is clear
	NEAR_SHIFT
	xba
	bne away
	ora <draw_sx
place:	; A = its place
	sta <draw_gy
	ldx a:.loword(RECORDS) + o_pic,y
	beq new
known:
	lda f:o_bank,x
	tax
	stx <draw_corner
	lda f:o_bank - 2,x
	sta <draw_p			; its upper byte is draw_count
	and #CLASS_OF
	tax
	tsc
	cmp <draw_large_floor
	bcc exact
fits:
	tya
	eor <draw_half
	bit #TURN
	beq worse
	lda <draw_left + 16,x
	sec
	sbc <draw_count
	bcc none_better
	sta <draw_left + 16,x
	lda <draw_gy
	clc
	jmp (DRAW_D + draw_corner)
worse:
	lda <draw_left,x
	sec
	sbc <draw_count
	bcc none
	sta <draw_left,x
	lda <draw_gy
	clc
	jmp (DRAW_D + draw_corner)
new:
	jmp look_up
again:
	ldx a:.loword(RECORDS) + o_pic,y
	jmp known
	; Beside the zone. Most cannot reach the screen and are not large: those are done here
out:
	cmp #SCREEN_W
	bcc edge_right
	cmp #BELOW_0 - BESIDE
	bcs :+
	IS_FAR FAR_RIGHT, FAR_LEFT, run_across
	bra ordinary
:
	jmp edge_left
edge_right:
	jmp edge
away:
	xba
	IS_FAR FAR_BELOW, FAR_ABOVE, run_down
ordinary:
	PASSES no_flags, x
	jmp shared_next
no_flags:
	ldx #0
	jmp rare
exact:	; near the end of the table: draw_large_floor is as far above draw_last as the largest picture needs, so only from here on it has to be asked exactly
	sec
	sbc <draw_count
	cmp <draw_last
	bcs fits
	tya
	eor <draw_half
	bit #TURN
	beq none
none_better:
	txa
	ora #16
	tax
none:	; its half of its class has nothing left for it, or the table has not. It is in the zone, so it could be seen
	lda <draw_p
	and #CLASS_OF
	cmp #2 * ACTOR
	bcc none_low
	cmp #2 * DOOR
	beq last			; draw_left has 0 for it, so every door with a count comes here
none_ask:
	MORE
	bcc none_known
	jmp again
none_low:
	lda <draw_half
	lsr
	bcc none_ask
	LESSER_ASKS none_ask
none_known:
	lda <draw_asked,x
	clc
	adc <draw_count
	sta <draw_asked,x
	inc <draw_lost
	jmp shared_next
last:	; no picture but a door (a slot, or a sprite whose copies all show one picture): the long way
	lda <draw_gy
	xba
	and #$00FF
	sta <draw_gy
	jmp careful

shared_begin:	; Y = the link to the first object
	FAR_PLACES
	tyx
	bmi flags
	jmp object
look_up:
	FIND_PICTURE
	jmp known
rest:
	txa
	and #CHAIN_HANDLE
	bne @another
	jmp end
@another:
	tay
	txa
	and #$007F
	cmp #HOLD_ACROSS
	bne slow
	HELD o_x, o_sx, draw_low_x, draw_held_x
	IS_FAR FAR_RIGHT, FAR_LEFT, run_across
slow:
	jmp rare
flags:	; X = a link with bit 15
	txa
	eor #CHAIN_CLOSER | HOLD_DOWN
	bit #$007F
	bne both
	tay				; held up and down only
	lda a:.loword(RECORDS) + o_x + 1,y
	sec
	sbc <draw_cam_x
	NEAR_SHIFT
	bra held
both:
	dec				; without HOLD_ACROSS
	bit #$007F
	bne rest
	tay
	HELD o_x, o_sx, draw_low_x, draw_held_x
held:
	cmp #ZONE_W
	bcs out_held
	sta <draw_sx
	HELD o_y, o_sy, draw_low_y, draw_held_y
	xba
	bne away_held
	ora <draw_sx
	jmp place
away_held:
	xba
	IS_FAR FAR_BELOW, FAR_ABOVE, run_down
	inc
	beq held_rare			; it was 0 less 1
	PASSES held_rare, a
	jmp shared_next
held_rare:
	jmp rare			; X = its flags still
out_held:	; its line is kept, as if it were on the screen
	cmp #SCREEN_W
	bcc held_edge
	cmp #BELOW_0 - BESIDE
	bcs held_left
	IS_FAR FAR_RIGHT, FAR_LEFT, run_across
	PASSES held_rare, a
	HELD o_y, o_sy, draw_low_y, draw_held_y
	bmi held_rare			; it was 0 less 1
	jmp shared_next
	; At the left or right edge. A = x in the zone, X = its flags
edge_left:
	ora #$10000 - BELOW_0		; now it is negative
edge:
	sta <draw_sx
	stz <draw_corner_x
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	bra edge_y
held_left:
	bmi held_rare			; it was 0 less 1
	ora #$10000 - BELOW_0
held_edge:
	sta <draw_sx
	stx <draw_corner_x
	HELD o_y, o_sy, draw_low_y, draw_held_y
edge_y:
	xba
	bne edge_rare
	clc
	adc <draw_sx			; A byte of x below 0 takes 1 from y; every part, and those right of the edge, give it back
	sta <draw_gy
	ldx a:.loword(RECORDS) + o_pic,y
	beq edge_rare
	lda f:o_bank,x
	tax
	stx <draw_corner
	lda f:o_bank - 2,x
	sta <draw_p
	GROUP
	lda <draw_left,x
	sec
	sbc <draw_count
	bcc edge_none
	sta <draw_before
	ENOUGH
	bcc edge_none
	lda <draw_before
	sta <draw_left,x
	lda <draw_sx
	bmi :+
	cmp #SCREEN_W + LEFT
	bcs cut_right
	lda <draw_p
	bit #NARROW_RIGHT
	bne whole
cut_right:
	ldx #.loword(fix_right)
	bra cut
:
	cmp #.loword(LEFT - NARROW)
	bcc cut_left
	lda <draw_p
	bit #NARROW_LEFT
	bne whole
cut_left:
	ldx #.loword(fix_left)
cut:
	stx <draw_special
	tsx
	stx <draw_before
whole:
	lda <draw_gy
	clc
	jmp (DRAW_D + draw_corner)
edge_rare:
	ldx <draw_corner_x
	jmp rare
edge_none:
	lda <draw_p
	and #CLASS_OF
	cmp #2 * ACTOR			; for those `careful` asks once more, and draw_left has 0 for a DOOR, as at `none`
	bcs edge_rare
	lda <draw_half
	lsr
	bcc edge_rare			; so far there was room for all
	LESSER_ASKS edge_rare
	jmp none_known
	FAR_RUN run_across, o_x, draw_far_x, FAR_RIGHT + FAR_LEFT, object, flags, last_one
	FAR_RUN run_down, o_y, draw_far_y, FAR_BELOW + FAR_ABOVE, object, flags, last_one
last_one:
	jmp end
.endmacro

; DRAW_LOOP: the loop of one bank. bank: its address; parts: most entries of a picture in it; fields: "r" or "c", which records it reads (draw.inc); across, down:
; so far from its middle no picture of this bank reaches.
; It begins with a table: rows that are no pictures, and jumps, at the places that draw.inc and slots.inc name (FULL_BEGIN, NO_ROW, ASLEEP_ROW, ...).
; An object goes through it like this. Each label says what it expects:
;	first		from draw_objects: the chain's first link
;	next, object	the next one: a link without flags. In the zone it is drawn at once (PLACE); that is the main way, and all else is written to keep it short
;	closer_a to _d	a link with flags (CLOSER): held on its pixel; closer_rest: the chain's end, and whatever is rare
;	draw_N, info_N	where a picture comes back to: its entries get their word for the line manager; `stored`: on to the next one
;	x_out, y_out	beside the zone: at the left or right edge, or not to be seen, or a large one that still reaches the screen (`far`)
;	rare		any object at any place with any flags; rare_known: its place is known already (a part of a boss comes in here)
;	fix_right, fix_left, fix_large, prioritize	behind a picture that needs care (draw_special): its entries are gone over once more
;	pack		hidden entries go back into the table when it is nearly full
;	full_next	from here on every object is asked for its entries first: CAREFUL_LOOP, and `careful` for what is not simply in the zone
;	asleep		a picture whose tiles are not there: the loader (sprite_service); turns_ask: the same for a turning one (turn_ask)
;	refresh		picture 0: the object has another one than before
.macro DRAW_LOOP bank, parts, fields, across, down
	; From these places in the zone on, to the other side and round again, no picture reaches the screen: one comparison (FAR_RUN)
	FAR_RIGHT	= SCREEN_W + (across) + LEFT
	FAR_LEFT	= (across) - LEFT
	FAR_BELOW	= SCREEN_H + (down) + UP
	FAR_ABOVE	= (down) - UP
	.assert (across) >= ORDINARY_REACH && (down) >= ORDINARY_REACH, error, "what is far is not near"
	o_bank	= bank
	o_x	= .ident(.concat(fields, "_x"))
	o_y	= .ident(.concat(fields, "_y"))
	o_draw	= .ident(.concat(fields, "_draw"))
	o_pic	= .ident(.concat(fields, "_pic"))
	o_pics	= .ident(.concat(fields, "_pics"))
	o_frame	= .ident(.concat(fields, "_frame"))
	o_dir	= .ident(.concat(fields, "_dir"))
	o_sx	= .ident(.concat(fields, "_sx"))
	o_sy	= .ident(.concat(fields, "_sy"))
.p816
.a16
.i16
refresh_row:
	.addr refresh			; picture 0: not known yet
	jmp full_begin			; at FULL_BEGIN: where draw_objects goes when the table is nearly full
	.assert .loword(refresh_row) = 0, lderror, "every bank of pictures begins with its loop: picture 0 and FULL_BEGIN are places in the bank"
	jmp full_next			; at FULL_NEXT: what draw_special is
	.addr nothing			; at NO_ROW: a row for objects whose picture does not exist
	.addr asleep			; at ASLEEP_ROW: for a slot that shows nothing yet
	.addr nothing			; at UNBORN_ROW: for an object that had no turn yet. The original draws an empty rectangle until its first one (step.s, born_now)
	jmp shared_begin		; at SHARED_BEGIN and SHARED_NEXT: the same when the places are shared out
	jmp rare_known			; at LOOP_KNOWN: a part of a boss (src/bosses/picture.s): object Y at draw_sx, draw_gy. draw_priority is 0
	CAREFUL_LOOP
	.assert shared_next - refresh_row = SHARED_NEXT, error, "SHARED_NEXT"

; ---- The loop. S = the table, D = DRAW_D, DB = $40, Y = the object ----
	DRAWN 0, closer_a
	DRAWN 3, closer_a
	CLOSER closer_a
	DRAWN 2, closer_b
	DRAWN 5, closer_b
	CLOSER closer_b
	DRAWN 4, closer_c
	DRAWN 6, closer_c
	CLOSER closer_c

; info_N: a picture with N entries comes with X = S and A = the word (handle and class). Every second entry gets another turn, so that
; a large body does not go or stay as a whole. 11 cycles for each.
	.align 2
	.if parts & 1
	.byte 0				; so that pictures with 2 and 4 entries come to an even address
	.endif
	.repeat parts - 1, k
.ident(.sprintf("info_%d", parts - k)):
	sta f:INFO + 4 * (parts - 1 - k),x
	eor #TURN
	.endrepeat
info_1:
	sta f:INFO,x
stored:
	cpx <draw_floor
	bcc to_special
next:
	ldx a:.loword(RECORDS) + o_draw,y
	bmi closer_d
	txy
object:					; carry is set
	PLACE
to_special:
	jmp (DRAW_D + draw_special)
	DRAWN 1, closer_d
	CLOSER closer_d
first:	; Y = the link to the first object
	FAR_PLACES
	tyx
	sec
	bpl first_plain
	jmp closer_d
first_plain:
	jmp object

; ---- All other links with bit 15: the end, one that is held across only, or something rare. X = the link ----
closer_rest:
	txa				; without a handle it is the end
	and #CHAIN_HANDLE
	beq end
	tay
	txa
	and #$007F
	cmp #HOLD_ACROSS
	bne rest_x
	HELD o_x, o_sx, draw_low_x, draw_held_x
	cmp #ZONE_W
	bcs across_beside
	sta <draw_sx
	lda a:.loword(RECORDS) + o_y + 1,y
	sbc <draw_cam_y			; carry is clear
	NEAR_SHIFT
	TO_PICTURE rest_beside
end:
	jml draw_objects_done
across_beside:
	IS_FAR FAR_RIGHT, FAR_LEFT, run_x
rest_beside:
	jmp rare
	; One that was hit, or needs another priority, and is in the zone: 195 cycles, and 260 with another priority. X = its flags
rest_x:
	lsr
	bcs @rest_held_x			; HOLD_ACROSS
	lda a:.loword(RECORDS) + o_x + 1,y
	sec
	sbc <draw_cam_x
	NEAR_SHIFT
	bra :+
@rest_held_x:
	HELD o_x, o_sx, draw_low_x, draw_held_x
:
	cmp #ZONE_W
	bcs rest_beside
	sta <draw_sx
	txa
	bit #HIT
	beq rest_y
	and #HIT_RIGHT
	bne @rest_hit_right
	dec <draw_sx
	dec <draw_sx
@rest_hit_right:
	inc <draw_sx
	lda <draw_sx
	cmp #ZONE_W
	bcs rest_beside
	txa
rest_y:
	and #HOLD_DOWN
	bne :+
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	bra :++
:
	HELD o_y, o_sy, draw_low_y, draw_held_y
:
	xba
	bne rest_beside
	ora <draw_sx
	sta <draw_gy
	txa
	and #PRIORITY_FLAGS
	beq @rest_draw
	xba
	lsr
	sta <draw_priority
	ldx #.loword(prioritize)
	stx <draw_special
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor			; so that the picture comes back to draw_special
@rest_draw:
	lda <draw_gy
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)
prioritize:	; behind a picture that needs no care but another priority. X = S. All of its sprites are on the screen, so nothing has to be given back
	lda <draw_real_floor
	sta <draw_floor
	lda <draw_next
	sta <draw_special
@prioritize_one:
	lda f:ENTRY + 2,x
	eor <draw_priority
	sta f:ENTRY + 2,x
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc @prioritize_one
	stz <draw_priority
	tsx
	jmp stored

; ---- Any object at any place: draw_sx, draw_gy = its place in the zone, with sign. X = its flags, Y = the object ----
rare:
	txa
	lsr
	bcs rare_held_x
	lda a:.loword(RECORDS) + o_x + 1,y
	sec
	sbc <draw_cam_x
	SIGNED_SHIFT
	bra rare_x
rare_held_x:
	HELD o_x, o_sx, draw_low_x, draw_held_x
	and #NEAR_MASK
	sta a:.loword(RECORDS) + o_sx,y	; that may have been 0 less 1
	SIGNED
rare_x:
	sta <draw_sx
	txa
	bit #HIT
	beq rare_x_done
	bit #HIT_RIGHT
	bne rare_hit_right
	dec <draw_sx
	dec <draw_sx
rare_hit_right:
	inc <draw_sx
rare_x_done:
	and #HOLD_DOWN
	bne rare_held_y
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	SIGNED_SHIFT
	bra rare_y
rare_held_y:
	HELD o_y, o_sy, draw_low_y, draw_held_y
	and #NEAR_MASK
	sta a:.loword(RECORDS) + o_sy,y
	SIGNED
rare_y:
	sta <draw_gy
	txa
	and #PRIORITY_FLAGS
	xba
	lsr
	sta <draw_priority		; what its sprites need, else 0: `prioritize` or `fixed` does it
rare_known:	; the place is known: draw_sx, draw_gy. draw_real_floor is $FFFF while the places are shared out, so then everybody goes to `careful`
	tsx
	cpx <draw_real_floor
	bcs placed
	jmp careful
placed:	; there is room
	lda <draw_gy
	cmp #ZONE_H
	bcc placed_line
	jmp far_placed
placed_line:
	lda <draw_sx
	cmp #ZONE_W
	bcc as_it_is
	jmp beside
as_it_is:	; a picture that needs no care; its sprites may need another priority
	lda <draw_priority
	beq to_picture
	ldx #.loword(prioritize)
at_edge:	; X = what has to be done afterwards
	stx <draw_special
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor			; so that the picture comes back to draw_special
to_picture:
	lda <draw_gy
	xba
	clc
	adc <draw_sx			; A byte of x below 0 takes 1 from y; every part, and those right of the edge, give it back
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)

; ---- Beside the zone: not on the screen, or at its left or right edge ----
; Most pictures are narrow and need no care as long as they are on the screen: the flags in front of the picture say so.
	FAR_RUN run_x, o_x, draw_far_x, FAR_RIGHT + FAR_LEFT, object, closer_d, run_end
	FAR_RUN run_y, o_y, draw_far_y, FAR_BELOW + FAR_ABOVE, object, closer_d, run_end
run_end:
	jml draw_objects_done
x_out_far:
	jmp x_far
	.align 2
x_out:	; An object without flags. A = place in the zone, the bits from 15 on are missing
	cmp #BELOW_0 - BESIDE
	bcs x_left
	cmp #SCREEN_W
	bcs x_out_far
	sta <draw_sx
	cmp #SCREEN_W + LEFT
	bcs x_right_cut
	ldx a:.loword(RECORDS) + o_pic,y
	bne :+
	FIND_PICTURE
:
	lda f:bank,x
	tax
	lda f:bank - 2,x
	bit #NARROW_RIGHT
	beq x_right_cut
x_as_it_is:
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	xba
	bne x_beside
	clc
	adc <draw_sx			; as in to_picture
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)
x_beside:
	jmp far
x_right_cut:
	ldx #.loword(fix_right)
	bra x_at_edge
	.align 2
x_left:
	ora #$10000 - BELOW_0		; now it is negative
	sta <draw_sx
	cmp #.loword(LEFT - NARROW)
	bcc x_left_cut
	ldx a:.loword(RECORDS) + o_pic,y
	bne :+
	FIND_PICTURE
:
	lda f:bank,x
	tax
	lda f:bank - 2,x
	bit #NARROW_LEFT
	bne x_as_it_is
x_left_cut:
	ldx #.loword(fix_left)
x_at_edge:
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	xba
	bne x_beside
	clc
	adc <draw_sx
	stx <draw_special
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor			; so that the picture comes back to draw_special
	ldx a:.loword(RECORDS) + o_pic,y
	clc
	jmp (0,x)

; The same for a place that is known, and its priority
beside:	; A = draw_sx, not in the zone; draw_gy is
	bmi beside_left
	cmp #SCREEN_W
	bcs beside_far
	cmp #SCREEN_W + LEFT
	bcs right_cut
	lda #NARROW_RIGHT
	bra beside_narrow
beside_left:
	cmp #.loword(-BESIDE)
	bcc beside_far
	cmp #.loword(LEFT - NARROW)
	bcc left_cut
	lda #NARROW_LEFT
beside_narrow:
	sta <draw_corner
	ldx a:.loword(RECORDS) + o_pic,y
	bne :+
	FIND_PICTURE
:
	lda f:bank,x
	tax
	lda f:bank - 2,x
	bit <draw_corner
	beq @beside_cut
	jmp as_it_is
@beside_cut:
	lda <draw_sx
	bmi left_cut
right_cut:
	ldx #.loword(fix_right)
	jmp at_edge
left_cut:
	ldx #.loword(fix_left)
	jmp at_edge
beside_far:
	jmp far_placed

; ---- Objects that are held and beside the zone ----
	OUT_HELD "down_out", CHAIN_CLOSER | HOLD_DOWN
	OUT_HELD "both_out", CHAIN_CLOSER | HOLD_ACROSS | HOLD_DOWN

; ---- A picture that is not large and not on the screen, or a large one, whose middle is not in the zone but may still reach the screen ----
; Objects without flags. x_far: A = the place in the zone, y_out: the line in it, turned round. `far` asks for no place: most have an ordinary picture and are done
	.align 2
x_far:
	cmp #FAR_RIGHT
	bcc far
	cmp #BELOW_0 - FAR_LEFT
	bcs far
	jmp run_x
	.align 2
y_out:
	xba
	cmp #FAR_BELOW
	bcc far
	cmp #BELOW_0 - FAR_ABOVE
	bcs far
	jmp run_y
	.align 2
far:
	PASSES far_looks, x
	ldx a:.loword(RECORDS) + o_draw,y	; `next` in line: its jump would cost what PASSES asks for
	bmi far_closer
	txy
	sec
	PLACE
far_closer:
	sec
	jmp closer_d
far_looks:	; its picture is large, or not known yet: now its place counts
	lda a:.loword(RECORDS) + o_x + 1,y
	sec
	sbc <draw_cam_x
	SIGNED_SHIFT
	sta <draw_sx
	lda a:.loword(RECORDS) + o_y + 1,y
	clc
	sbc <draw_cam_y
	SIGNED_SHIFT
	sta <draw_gy
far_placed:	; the same when draw_sx, draw_gy are known
	ldx a:.loword(RECORDS) + o_pic,y
	bne :+
	FIND_PICTURE
:
	cpx <draw_large
	bcs far_is_large
	cpx #UNBORN_ROW
	bne far_skip
	lda #0				; it had no turn yet (UNBORN_ROW): from its first one on it may be a large one, so its picture is looked for once more then
	sta a:.loword(RECORDS) + o_pic,y
far_skip:	; nothing of it is on the screen. While the places are shared out, it gives back what `careful` took for it
	lda <draw_half
	lsr
	bcc far_skipped
	ldx <draw_group
	lda <draw_left,x
	clc
	adc <draw_count
	sta <draw_left,x
far_skipped:
	jmp skip
far_is_large:
	LARGE_NEAR far_skip
	lda f:bank,x
	tax
	tsc
	cmp <draw_large_floor
	bcs large_has_room
	lda f:bank - 2,x
	sta <draw_p
	ENOUGH
	bcs large_has_room
	jmp careful_none		; perhaps it cannot be seen
large_has_room:
	txa
	sec
	sbc #DATA
	tax
	lda <draw_gy
	bra large_placed
; large_check: a large picture has begun, but perhaps there are too few entries for it. A = its place
large_check:
	sta <draw_corner
	ldx a:.loword(RECORDS) + o_pic,y
	lda f:bank,x
	tax
	lda f:bank - 2,x
	sta <draw_p
	ENOUGH
	bcc large_lost
	txa
	adc #LARGE_CHECKED - 1		; carry is set
	sta <draw_p
	lda <draw_corner
	clc
	jmp (DRAW_D + draw_p)
large_lost:	; are there places that were only kept for others? Then once more
	lda <draw_half			; while the places are shared out `careful` has asked before
	lsr
	bcs large_again
	MORE
	bcc large_refused
	lda <draw_floor
	inc
	beq large_again			; at an edge, and in the careful loop: the picture has to come back in any case
	lda <draw_real_floor
	sta <draw_floor
large_again:
	lda <draw_corner
	bra large_check
large_refused:
	inc <draw_lost
	jmp nothing
skip:	; on to the next object, from anywhere but the main way
	stz <draw_priority
	tsx
	jmp stored

; edge_large: a large picture that may reach over an edge. A = its place, as for every picture; X = its data: where its code goes on without
; the questions, and its corner.
; Every entry is put into the table first and then gone over by fix_large.
edge_large:
	sec
	sbc <draw_sx			; that may be below 0
	xba
	and #$00FF
large_placed:
	sta <draw_gy
	lda <draw_half
	lsr
	bcc no_group
	stx <draw_p
	lda f:bank + DATA - 2,x
	GROUP				; for `pack`
	ldx <draw_p
no_group:
	lda <draw_sx
	clc
	adc f:bank + 2,x
	sta <draw_corner_x
	lda <draw_gy
	clc
	adc f:bank + 4,x
	sta <draw_corner_y
	xba
	and #$FF00
	clc
	adc <draw_corner_x
	sta <draw_corner
	lda f:bank,x
	sta <draw_p
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor
	ldx #.loword(fix_large)
	stx <draw_special
	lda <draw_gy
	xba
	and #$FF00
	clc
	adc <draw_sx
	clc
	jmp (DRAW_D + draw_p)

; ---- After a picture that needs care ----
; draw_special is one of these after such a picture, and draw_next at all other times. X = S, draw_before = S before the picture.
fix_right:	; hide what begins right of the screen
@entry:
	lda f:ENTRY,x
	bit #$0080
	bne @on_screen_x
	lda #HIDDEN_Y << 8
	sta f:ENTRY,x
@on_screen_x:
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc @entry
	bra fixed
fix_left:	; what begins left of it needs its ninth bit and the line that it lost, or is hidden
	lda f:ENTRY,x
	bit #$0080
	beq left_seen
	adc #$0100			; carry is clear
	CUT_LEFT
left_seen:
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc fix_left
fixed:	; the sprites get the priority that the object's flags ask for: 35 cycles for each
	lda <draw_real_floor
	sta <draw_floor
	lda <draw_next
	sta <draw_special
	lda <draw_priority
	beq @end
	tsx
@entry:
	lda f:ENTRY + 2,x
	eor <draw_priority
	sta f:ENTRY + 2,x
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc @entry
	stz <draw_priority
@end:
	tsx
	cpx <draw_real_floor		; $FFFF when the places are shared out
	bcc pack
	cpx <draw_large_floor
	bcc pack
	jmp next			; carry is set

; pack: the table is nearly full, or its places are shared out: the entries that the edge of the screen hides are given back, and the others move together.
; X = S, draw_before = S before the picture. 18 cycles for each entry above the first hidden one, which all stay; 30 for each one below it, 90 more for one that moves.
pack:
	stx <draw_sx
	ldx <draw_before
@four:	txa
	sec
	sbc #16
	bcc @each			; before the table's fourth entry
	cmp <draw_sx
	bcc @each
	.repeat 4, K
	lda f:ENTRY - 4 * K - 4,x
	cmp #HIDDEN_Y << 8
	beq .ident(.sprintf("pack_first_%d", K))
	.endrepeat
	txa
	sec
	sbc #16
	tax
	bra @four
@each:	cpx <draw_sx
	beq @nobody
	dex
	dex
	dex
	dex
	lda f:ENTRY,x
	cmp #HIDDEN_Y << 8
	bne @each
	bra pack_first
@nobody:
	jmp stored			; none is hidden
	.repeat 4, K
.ident(.sprintf("pack_first_%d", 3 - K)):
	dex
	dex
	dex
	dex
	.endrepeat
pack_first:
	txa
	adc #3				; carry is set. From here on they stay
	sta <draw_gy
	bra pack_test
pack_one:
	dex
	dex
	dex
	dex
	lda f:ENTRY,x
	cmp #HIDDEN_Y << 8
	beq pack_test
	lda <draw_gy
	sec
	sbc #4
	sta <draw_gy
	stx <draw_corner
	lda f:INFO,x
	sta <draw_corner_x
	lda f:ENTRY + 2,x
	sta <draw_corner_y
	lda f:ENTRY,x
	ldx <draw_gy
	sta f:ENTRY,x
	lda <draw_corner_y
	sta f:ENTRY + 2,x
	lda <draw_corner_x
	sta f:INFO,x
	lda <draw_corner		; and the two bits
	lsr
	lsr
	adc <draw_bits			; carry is set
	tax
	sep #$20
	.a8
	lda f:BITS,x
	sta <draw_p
	rep #$20
	.a16
	lda <draw_gy
	lsr
	lsr
	adc <draw_bits			; carry is set
	tax
	sep #$20
	.a8
	lda <draw_p
	sta f:BITS,x
	rep #$20
	.a16
	ldx <draw_corner
pack_test:
	cpx <draw_sx
	bne pack_one
	lda <draw_gy
	sec
	sbc <draw_sx
	sta <draw_p			; so many bytes come back: at least one entry's
	clc
	adc <draw_hidden
	sta <draw_hidden
	lda <draw_half
	lsr
	bcc @given_back
	ldx <draw_group
	lda <draw_left,x
	clc
	adc <draw_p
	sta <draw_left,x
@given_back:
	; The entries from draw_sx to draw_gy are free again: hidden, and of the usual size, as the next picture expects them
	ldx <draw_sx
	lda #HIDDEN_Y << 8
@hide_one:
	sta f:ENTRY,x
	inx
	inx
	inx
	inx
	cpx <draw_gy
	bne @hide_one
	lda <draw_gy
	lsr
	lsr
	adc <draw_bits			; carry is set
	sta <draw_p
	lda <draw_sx
	lsr
	lsr
	adc <draw_bits			; carry is set
	tax
	sep #$20
	.a8
	lda <draw_usual
@size_one:
	sta f:BITS,x
	inx
	cpx <draw_p
	bne @size_one
	rep #$20
	.a16
	ldx <draw_gy
	txs
	jmp stored

; fix_large: every entry again, from the corner of the picture
fix_large:
	cpx <draw_before
	bcc @fix_one
	jmp fixed
@fix_one:
	lda f:ENTRY,x
	sec
	sbc <draw_corner		; low byte: x from the corner, high byte: y
	sta <draw_gy
	and #$00FF
	clc
	adc <draw_corner_x
	sta <draw_sx			; x on the screen, signed
	lda <draw_gy + 1
	and #$00FF
	clc
	adc <draw_corner_y
	cmp #SCREEN_H			; y on the screen
	bcc fix_large_y_seen
	cmp #.loword(-15)
	bcs fix_large_y_seen
fix_large_hide:
	lda #HIDDEN_Y << 8
	sta f:ENTRY,x
	bra fix_large_next
fix_large_y_seen:
	xba
	and #$FF00
	sta <draw_gy
	lda <draw_sx
	cmp #SCREEN_W
	bcs fix_large_beside
	ora <draw_gy
	sta f:ENTRY,x
	bra fix_large_next
fix_large_beside:
	cmp #.loword(-15)
	bcc fix_large_hide
	and #$00FF
	ora <draw_gy
	CUT_LEFT
fix_large_next:
	inx
	inx
	inx
	inx
	jmp fix_large

; ---- The table is nearly full. From here on it is as if the places were shared out, and nobody's share had an end ----
; 90 cycles, once in a frame
full_next:	; from a picture that has come back: Y = the object that was drawn
	ldx a:.loword(RECORDS) + o_draw,y
	txy
full_begin:	; Y = a link
	lda #$4000
	.repeat DRAW_CLASSES, k
	sta <draw_left + 2 * k
	sta <draw_left + 2 * k + 16
	.endrepeat
	stz <draw_left + 2 * DOOR
	stz <draw_left + 2 * DOOR + 16
	lda #$FFFF
	sta <draw_floor
	sta <draw_real_floor
	lda #SHARED_NEXT
	sta <draw_next
	sta <draw_special
	jmp shared_begin

; ---- Any object when the table is nearly full or its places are shared out. Its place is draw_sx, draw_gy, with sign; draw_priority ----
; It is drawn (`placed`) when there is room for all of its entries and its half of its class may still have them; else it is lost, or passed by when it could not be
; seen in any case. `careful_row`: X = another row than its own
careful:
	ldx a:.loword(RECORDS) + o_pic,y
	bne careful_row
	FIND_PICTURE
careful_row:	; X = the row of its picture
	lda f:bank,x
	tax
	lda f:bank - 2,x
	sta <draw_p
	and #CLASS_OF
	cmp #2 * DOOR
	beq careful_door
	lda <draw_half
	lsr
	bcs careful_shared
	ENOUGH
	bcc careful_none
	jmp placed
careful_shared:	; what this half of its class may still have
	lda <draw_p
	GROUP
	lda <draw_left,x
	sec
	sbc <draw_count
	bcc careful_none
	sta <draw_corner
	ENOUGH
	bcc careful_none
	lda <draw_corner
	sta <draw_left,x
	jmp placed
careful_door:	; no picture but a door. The loader decides, or it is a sprite whose copies all show the picture of slot k: 4 * (k + 1) in place of a count
	lda <draw_count
	beq door_itself
	lsr
	dec
	dec
	tax
	tya
	cmp a:.loword(slot_owner),x
	beq door_itself
	lda a:.loword(slot_row),x
	tax
	bra careful_row
door_itself:
	stz <draw_p			; it takes nothing yet
	stz <draw_group			; `far_skip` gives that back. The word may be older than this frame: any address
	jmp placed
careful_away:
	jmp skip
careful_none:	; There is no room for it. That matters only when it can be seen
	IS_NEAR careful_away
	ldx a:.loword(RECORDS) + o_pic,y
	cpx <draw_large
	bcc :+
	lda <draw_sx
	clc
	adc #BESIDE
	cmp #SCREEN_W + BESIDE
	bcs beside_zone
	lda <draw_gy
	cmp #ZONE_H
	bcc :+				; as at `none`
beside_zone:
	; The room's farthest reach says little of this one: ten spikes under the picture would ask for 60 entries as important ones, and in every second frame as many
	; things that can be seen would stay away. One that begins right of the screen or below it cannot be seen
	lda f:bank,x
	tax
	lda <draw_sx
	clc
	adc f:bank - DATA + 2,x		; its upper left corner: LARGE
	sec
	sbc #SCREEN_W
	bpl careful_skip
	lda <draw_gy
	clc
	adc f:bank - DATA + 4,x
	sec
	sbc #SCREEN_H
	bpl careful_skip
:
	lda <draw_half
	lsr
	bcs careful_shares
	MORE				; so far there was room for all
	bcc careful_lost
	jmp careful
careful_shares:
	ldx <draw_group
	txa
	and #CLASS_OF
	cmp #2 * ACTOR
	bcs careful_asks
	sec
	LESSER_ASKS careful_asks
	bra careful_refused
careful_asks:
	MORE
	bcc careful_refused
	jmp careful
careful_refused:
	inc <draw_lost
	lda <draw_asked,x
	clc
	adc <draw_count
	sta <draw_asked,x
careful_skip:
	jmp skip
careful_lost:
	inc <draw_lost
	jmp skip

; ---- A picture without a part ----
	DOORSTEP 0
nothing:	; from any picture, also from one at an edge: nobody has to go over its entries
	lda <draw_real_floor
	sta <draw_floor
	lda <draw_next
	sta <draw_special
	jmp skip
beyond:	; a frame that its sprite does not have
	lda #NO_ROW
	sta a:.loword(RECORDS) + o_pic,y
	bra nothing

; ---- A picture that comes and goes: its door. The loader sends it, or says where it is already ----
; asleep_large and asleep_far are the same for a large sprite: its row leads to a door that looks like a large picture (LARGE), so what may reach the screen
; from outside the zone comes here too
	.align 2
	.word .loword(asleep_far), 0, 0	; what every large picture has in front of it (LARGE)
	.res STUB - 2
	DOORSTEP 0
asleep_large:
	bra asleep
	.align 2
	DOORSTEP 0
asleep:	; A = its place, draw_sx = x in the zone
	sec
	sbc <draw_sx			; that may be below 0
	xba
	and #$00FF
	sta <draw_gy
asleep_far:	; draw_gy too is there already
	lda <draw_real_floor
	sta <draw_floor
	lda <draw_next
	sta <draw_special
	ldx a:.loword(RECORDS) + o_pics,y
	lda f:bank - 4,x		; what the loader knows of the sprite
	tsx
	stx <draw_at
	ldx <draw_stack
	txs
	jsl sprite_service		; keeps Y
	ldx <draw_at
	txs
	bcs asleep_nothing				; there is nothing to see yet
	jmp rare_known
asleep_nothing:
	jmp skip

; ---- A turning picture that is not there (TURN_PICTURE): draw_corner = its place, X = 2 * its key. turns.s finds a place for it, or says which other one of its
; kind it can be: that one's row comes back, and it is entered behind its TURN_PICTURE. When there is none, nothing is drawn
turns_ask:
	tsc
	sta <draw_at
	lda <draw_stack
	tcs
	jsl turn_ask			; keeps Y
	bcs @nobody
	stx <draw_gy
	tax				; the row of that picture
	lda f:bank,x
	tax
	adc #TURN_BODY			; carry is clear
	sta <draw_p
	lda <draw_at
	tcs
	lda <draw_sx
	cmp #ZONE_W
	bcs @beside
@goes:
	ldx <draw_gy
	lda f:turn_tile,x
	tax
	lda <draw_corner
	clc
	jmp (DRAW_D + draw_p)
@beside:	; at the left or right edge: the one that was asked for may have been narrow, and this one is not
	asl
	lda f:bank - 2,x
	bcs @left
	ldx #.loword(fix_right)
	bit #NARROW_RIGHT
	bra @narrow_known
@left:
	ldx #.loword(fix_left)
	bit #NARROW_LEFT
@narrow_known:
	bne @goes
	stx <draw_special
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor			; so that the picture comes back to draw_special
	bra @goes
@nobody:
	lda <draw_at
	tcs
	jmp nothing

; ---- An object whose picture changed (row 0): find it in the room's table, then as for all others. 56 cycles ----
refresh:	; A = place
	sta <draw_p
	FIND_PICTURE
	lda <draw_p
	jmp (0,x)			; carry is clear
.endmacro

; TURN_PICTURE: in front of a picture that comes and goes for all who show it: key = its number in the room (loads.py). 25 cycles when it is there; else `turns_ask`.
; In: A = place, carry clear. Out: the same, and X = its first tile. Changes draw_corner
TURN_BODY	= 21			; bytes of it
.macro TURN_PICTURE key
	.local there, begin
begin:	sta <draw_corner
	lda f:turn_tile + 2 * (key)
	bne there
	ldx #2 * (key)
	jmp turns_ask
there:	sta f:turn_seen + 2 * (key)
	tax
	lda <draw_corner
	.assert * - begin = ::TURN_BODY, error, "turns_ask goes on behind it"
.endmacro

; SHARED: the door of a sprite whose copies all show the picture of slot k. Only one of them, the slot's owner, goes to the loader; the others go to the picture
; that the slot has now (slot_row). In: A = place, Y = the object.
; pictures.py writes one for each slot that loads.py marks as shared by all copies. The clc: the comparison leaves carry set for a handle
; above the owner's, and a picture adds the carry to its place.
.macro SHARED k
	.local owner
	.align 2
	DOORSTEP (k) + 1
.ident(.sprintf("shared_%d", k)):
	cpy a:.loword(slot_owner) + 2 * k
	beq owner
	ldx a:.loword(slot_row) + 2 * k
	clc
	jmp (0,x)
owner:
	jmp asleep
.endmacro
