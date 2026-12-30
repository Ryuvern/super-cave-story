; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The second walk: contact with the player and walls for every object. This file is the quick way, which most objects take every step:
; it only asks whether the object is near the player and whether it is still inside its box, the room around it where no wall changes
; anything. 63 cycles, with the way to the next object. A walker on a flat floor takes some 105 to 110, counted: each step it falls into the floor by
; its own gravity and is put back. Everything else is in after.s.
;
; SA-1, A and X 16 bits, DB = 0. In the walk itself D is the page of the object; HB (0 or 128) says which of the two in that page is meant, and A, X,
; Y are free at every label. The four quick ways at the end are the same code for four cases (P): what differs is which objects count as near.
;
; The carry is known at each place, so there is no clc or sec: p_low_x and e_box_y are one less for it.
.include "engine.inc"
.include "marks.inc"
.include "walk.inc"
.segment "WALK"

; The far entries, for step.s and for the bosses. What each does and changes stands at the routine itself, which is near: here in pass.s, or in
; contact.s
.macro FAR_ENTRY name, routine
	.export name : far
name:	jsr routine
	rtl
.endmacro
	FAR_ENTRY far_place_player, place_player
	FAR_ENTRY far_player_hurt, player_hurt
	FAR_ENTRY far_script_start, script_start
	FAR_ENTRY far_solid_soft, solid_soft		; for a boss's parts (src/bosses/contact.s)

; far_walk_after: contact and walls for all objects that are awake. Called with jsl. A16, X16, DB = 0. Leaves D = 0. Changes everything.
; First what holds for the whole walk: which boxes are void, how near is near (reaches), and by which of the four ways it goes (returns).
.export far_walk_after : far
far_walk_after:
	lda boxes_void
	ora water_moves
	beq :+
	ENGINE_CALL void_boxes
:	lda #RECORD_BLOCK		; the window begins at record 0
	sta BMAP
	stz window_base
	lda wide_objects		; other objects are there than in the step before: what is near is another number
	cmp reach_class
	beq :+
	jsr reaches
:	lda p_y + 1			; from here on he is at that place for all of them
	sec
	sbc reach_y
	sta p_low_y
	lda p_y
	clc
	adc #PLAYER_POINT
	sta p_point_y
	jsr place_player
	; Which way: 3 = all objects are small, 0 = some are broad, 1 = some are vast, 2 = shots fly and the walk notes who is near them
	lda wide_objects
	bne :+
	ldx #3
	bra @shots
:	ldx #0
	bit #SHAPE_VAST
	beq @shots
	inx
	stz shots_few
@shots:	lda shots_few
	beq @ways
	ldx #SHOTS_NOTED		; the objects that rest are not in this walk: shots_vs_objects asks for them itself (rest_hits)
	.assert SHOTS_NOTED = 2, error, "and the walk's way 2"
	stx shots_few
	stz near_end
@ways:	cpx way_now
	beq @start
	jsr returns
@start:
	lda p_flags
	and #PLAYER_ALIVE | PLAYER_HIDDEN
	cmp #PLAYER_ALIVE
	beq :+
	lda #$9000			; dead or hidden: far from every room
	sta p_low_x
:	lda shots_few
	beq :+
	jsr place_shots
:	lda #WINDOW
	tcd
	lda <r_link			; record 0 stands before the first object
	tcd
	bmi @link
	clc
	jmp (ret_object + 2)
@link:
	jmp link_0

; place_player: the bounds of the contact in x, p_low_x and p_point_x, from p_x, after the player has moved; with shots about shots_low and
; shots_width as well. Any D, DB = 0. Keeps X, Y. Changes A.
place_player:
	lda p_x + 1
	sec
	sbc reach_x
	sta p_low_x
	lda p_x
	clc
	adc #PLAYER_POINT
	sta p_point_x
	lda shots_few
	cmp #SHOTS_NOTED
	bne place_done

; place_shots: shots_low, shots_width: where the player or a shot can touch something, in x; him only while p_low_x is not $9000, which says that he
; is dead or hidden. Any D, DB = 0. Keeps X, Y. Changes A.
.assert SHOT_REACH >= REACH_X, error
place_shots:
	lda p_low_x
	cmp #$9000
	bne :+
	lda shots_from
	sec
	sbc #SHOT_REACH + 1
	sta shots_low
	lda shots_to
	bra @width
:	lda p_x + 1			; from the first of him and the shots ...
	bmi @all			; he stands left of the room: that is not in the order of the others. (No shot does: weapons.s)
	cmp shots_from
	bcc :+
	lda shots_from
:	sec
	sbc #SHOT_REACH + 1
	sta shots_low
	lda p_x + 1			; ... to the last
	cmp shots_to
	bcs @width
	lda shots_to
@width:	clc
	adc #SHOT_REACH
	sec
	sbc shots_low
	sta shots_width
	rts
@all:	lda #$7FFF
	sta shots_low
	lda #$FFFF
	sta shots_width
place_done:
	rts

; returns: the slow ways of after.s go back to the quick way X (0 to 3) from now on. Keeps Y. Changes A, X
returns:
	stx way_now
	txa
	asl a
	asl a
	asl a
	tax
	.repeat 2, H
	lda f:ways + 2 * H,x
	sta ret_walls + 2 * H
	lda f:ways + 4 + 2 * H,x
	sta ret_object + 2 * H
	.endrepeat
	rts
ways:
	.repeat 4, P
	.addr .loword(.ident(.sprintf("walls_%d_0", P))), .loword(.ident(.sprintf("walls_%d_1", P)))
	.addr .loword(.ident(.sprintf("object_%d_0", P))), .loword(.ident(.sprintf("object_%d_1", P)))
	.endrepeat
; reaches: another object has come: how near one has to be to touch him. A = wide_objects. Keeps X. Changes A, Y
.macro REACHES x_far, y_far
	lda #(x_far) + 1
	sta reach_x
	lda #2 * (x_far) + 1
	sta reach_wide
	lda #(y_far) + 1
	sta reach_y
	lda #2 * (y_far) + 1
	sta reach_high
	rts
.endmacro
reaches:
	sta reach_class
	tay
	bne :+
	REACHES REACH_NARROW, REACH_NARROW_Y
:	bit #SHAPE_VAST
	bne :+
	REACHES REACH_X, REACH_Y
:	REACHES REACH_FAR, REACH_Y

; Behind the last object: the end of far_walk_after
after_done:
	lda #0
	tcd
	rtl

; The ways to the next object that are not the usual one (LINK_*, engine.inc). A = D = e_link: its low byte says which, the rest is the next page
.repeat 2, H
.ident(.sprintf("link_%d", H)):
	and #$00FF
	tax
	tdc
	and #$7F00
	tcd
	jmp (.loword(.ident(.sprintf("links_%d", H))),x)
.endrepeat
; Two tables in one: LINK_SAME_HALF is behind all the others
links_0:
	.addr 0, 0
	.repeat 4, WIN
	.addr .loword(.ident(.sprintf("to_%d_0", WIN))), .loword(.ident(.sprintf("to_%d_1", WIN)))
	.endrepeat
	.addr .loword(after_done), .loword(level_done_0), .loword(walls_done_0)
links_1:
	.addr 0, 0
	.repeat 4, WIN
	.addr .loword(.ident(.sprintf("to_%d_0", WIN))), .loword(.ident(.sprintf("to_%d_1", WIN)))
	.endrepeat
	.addr .loword(after_done), .loword(level_done_1), .loword(walls_done_1)
links_end:
	.res <LINK_SAME_HALF - (links_end - links_0)
	.assert * = links_0 + <LINK_SAME_HALF, error, "The table of links"
	.addr .loword(same_0)
	.res links_1 - links_0 - 2
	.addr .loword(same_1)
.repeat 4, WIN
.repeat 2, H
.ident(.sprintf("to_%d_%d", WIN, H)):
	lda #RECORD_BLOCK + WIN
	sta BMAP
	lda #WIN * $2000
	sta window_base
	clc
	jmp (ret_object + 2 * H)
.endrepeat
.endrepeat
same_0:	clc
	jmp (ret_object)
same_1:	clc
	jmp (ret_object + 2)

; QUICK: one object. The lower record's quick way runs into the upper one's, and that jumps back to the lower one's. Three questions in a row: is it
; near him (or a shot) in x, is x still in its box, is y? Three times no trouble, and the next object follows. The way of a record that is not the
; usual next one has bit 15. P = 0: REACH_X, 1: REACH_FAR, 2: near him or a shot, 3: REACH_NARROW.
.macro QUICK P, H, REACH
	HB .set H * RECORD_SIZE
.ident(.sprintf("object_%d_%d", P, H)):		; C = 0
	lda HB + r_x + 1
	tax
	.if P = 2
	sbc shots_low
	cmp shots_width
	.else
	sbc p_low_x
	cmp #2 * (REACH) + 1
	.endif
	bcc .ident(.sprintf("near_way_%d_%d", P, H))
.ident(.sprintf("walls_%d_%d", P, H)):		; C = 1, X = e_x + 1
	txa
	sbc HB + r_box_x
	cmp HB + r_box_w
	bcs .ident(.sprintf("outside_way_%d_%d", P, H))
	lda HB + r_y + 1
	sbc HB + r_box_y
	cmp HB + r_box_h		; 0 when it has a mode
	bcs .ident(.sprintf("special_%d_%d", P, H))
.ident(.sprintf("next_%d_%d", P, H)):		; C = 0
	lda HB + r_link
	tcd
	bmi .ident(.sprintf("link_way_%d_%d", P, H))
.endmacro

; Outside of the box in y, or it has a mode, whose box is one place high here. In: A = y less the box's first place (e_box_y + 1), C = 1, Z = 1: just at
; that place, where every mode can hold. Elsewhere only those can that have a height of their own. The mode is the index of the way to go on
.macro SPECIAL P, H
	.local to_beyond, to_on_floor, to_falls, to_outside, to_no
	HB .set H * RECORD_SIZE
.ident(.sprintf("special_%d_%d", P, H)):
	bne to_beyond
	ldx HB + r_mode
	bmi to_falls
	jmp (.loword(.ident(.sprintf("exact_%d_%d", P, H))),x)
to_beyond:
	ldx HB + r_mode
	bmi to_on_floor
	jmp (.loword(.ident(.sprintf("beyond_%d_%d", P, H))),x)
to_on_floor:
	cmp #FALLS_INTO
	bcs to_outside
to_falls:	lda HB + r_floor
	cmp HB + r_y
	beq to_outside			; it did not fall: no touch
	sta HB + r_y
	stz HB + r_yspeed
	bcc .ident(.sprintf("next_%d_%d", P, H))
	dec HB + r_y + 2			; it fell over a border of 64 K
	clc
	bra .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("at_floor_%d_%d", P, H)):	; exactly on the floor without falling: nothing touches as long as y stays
	lda HB + r_floor
	cmp HB + r_y
	bne to_outside
	clc
	bra .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("same_free_%d_%d", P, H)):	; nothing happens there
	SAME_PLACE H, to_no
	bra .ident(.sprintf("next_%d_%d", P, H))
to_no:	rep #$20
to_outside:
	jmp .ident(.sprintf("outside_%d", H))
.endmacro
; MODE_SAME_*: is it exactly where it was, x and y to their lowest bytes? Then C = 0. The bytes above them are the same already. Goes to `no` with A8
.macro SAME_PLACE H, no
	sep #$20
	.a8
	lda H * RECORD_SIZE + r_x
	cmp H * RECORD_SIZE + r_low
	bne no
	lda H * RECORD_SIZE + r_y
	cmp H * RECORD_SIZE + r_low + 1
	bne no
	rep #$21
	.a16
.endmacro
; Shots are near in x, or he is. In its column and its row, too? Then the weapons compare them. It goes on to near
; with C = 0 or to the walls with C = 1, X = e_x + 1 both times
.macro SHOTS_NEAR H
	.local @x, on_walls
	HB .set H * RECORD_SIZE
.ident(.sprintf("near_shots_%d", H)):		; C = 0, X = e_x + 1, and it can be hit
	txa				; the shots in this column of cells, a bit for each ...
	and #MARK_CELLS
	tax
	lda f:FAR_MARKS_X,x
	beq @x
	sta w_1
	lda HB + r_y + 1		; ... and in this row
	and #MARK_CELLS
	tax
	lda f:FAR_MARKS_Y,x
	and w_1
	beq @x
	ldx near_end
	cpx #NEAR_AWAKE
	bcs :+
	sta near_shots,x
	tdc				; the object's handle, from D and the window
	and #$1F00
	ora window_base
	.if H
	ora #RECORD_SIZE
	.endif
	sta near_list,x
	inx
	inx
	stx near_end			; C = 0
	bra @x
:	stz shots_few			; too many: a walk of their own
	clc
@x:	ldx HB + r_x + 1
	txa				; and he?
	sbc p_low_x
	cmp reach_wide
	bcs on_walls
.ident(.sprintf("near_him_%d", H)):		; C = 0
	lda HB + r_y + 1
	sbc p_low_y
	cmp reach_high
	bcs on_walls
	jmp .ident(.sprintf("near_%d", H))
on_walls:	jmp .ident(.sprintf("walls_2_%d", H))
.endmacro
; The ways out of the quick way
.macro STUBS P, H
	.local @shots
	HB .set H * RECORD_SIZE
.ident(.sprintf("near_way_%d_%d", P, H)):
	.if P = 1
	jmp .ident(.sprintf("near_wide_%d", H))
	.elseif P = 2
	lda HB + r_bits			; C = 0. No shot can hit most of those that stand there: smoke, drops
	and #BIT_SHOOTABLE | BIT_STOPS_SHOTS
	bne @shots
	txa				; and he?
	sbc p_low_x
	cmp reach_wide
	bcs .ident(.sprintf("walls_%d_%d", P, H))
	jmp .ident(.sprintf("near_him_%d", H))
@shots:	jmp .ident(.sprintf("near_shots_%d", H))
	.else
	lda HB + r_y + 1		; C = 0. In y, too?
	sbc p_low_y
	.if P = 3
	cmp #2 * REACH_NARROW_Y + 1
	.else
	cmp #2 * REACH_Y + 1
	.endif
	bcs .ident(.sprintf("walls_%d_%d", P, H))
	jmp .ident(.sprintf("near_%d", H))
	.endif
.ident(.sprintf("outside_way_%d_%d", P, H)):
	jmp .ident(.sprintf("outside_%d", H))
.ident(.sprintf("link_way_%d_%d", P, H)):
	jmp .ident(.sprintf("link_%d", H))
.endmacro
; The other modes. In: A = y less the box's first place (e_box_y + 1), C = 1
.macro MODES P, H
	.local to_on, to_next, to_no, to_outside, to_risen, to_left
	HB .set H * RECORD_SIZE
.ident(.sprintf("exact_%d_%d", P, H)):
	.addr .loword(.ident(.sprintf("outside_%d", H))), .loword(.ident(.sprintf("at_floor_%d_%d", P, H))), .loword(.ident(.sprintf("same_free_%d_%d", P, H)))
	.addr .loword(.ident(.sprintf("same_hangs_%d_%d", P, H))), .loword(.ident(.sprintf("same_stands_%d_%d", P, H))), .loword(.ident(.sprintf("same_pushed_%d_%d", P, H)))
	.addr .loword(.ident(.sprintf("same_x_%d_%d", P, H))), .loword(.ident(.sprintf("wall_left_%d_%d", P, H))), .loword(.ident(.sprintf("wall_right_%d_%d", P, H)))
.ident(.sprintf("beyond_%d_%d", P, H)):
	.repeat 6
	.addr .loword(.ident(.sprintf("outside_%d", H)))
	.endrepeat
	.addr .loword(.ident(.sprintf("same_x_%d_%d", P, H))), .loword(.ident(.sprintf("wall_left_%d_%d", P, H))), .loword(.ident(.sprintf("wall_right_%d_%d", P, H)))
.ident(.sprintf("same_stands_%d_%d", P, H)):
	SAME_PLACE H, to_no
	lda HB + r_yspeed		; one that rises has left the floor
	bmi to_outside
	stz HB + r_yspeed
	lda HB + r_floor
	cmp HB + r_y
	beq to_on
	sta HB + r_y			; up to the floor: y gets smaller
	bcc to_next
	dec HB + r_y + 2
to_on:	clc
to_next:	jmp .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("same_hangs_%d_%d", P, H)):
	SAME_PLACE H, to_no
	lda HB + r_yspeed		; one that falls has left the ceiling
	beq to_risen
	bpl to_outside
	stz HB + r_yspeed
to_risen:	lda HB + r_floor
	cmp HB + r_y
	sta HB + r_y
	bcs to_on
	inc HB + r_y + 2
	jmp .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("same_x_%d_%d", P, H)):
	cmp HB + r_floor		; there it has its height
	bcs to_outside
	lda HB + r_x
	eor HB + r_low
	and #$00FF
	beq to_next
	bra to_outside
to_no:	rep #$20
to_outside:
	jmp .ident(.sprintf("outside_%d", H))
.ident(.sprintf("wall_left_%d_%d", P, H)):
	cmp HB + r_low			; still beside the wall's blocks?
	bcs to_outside
	lda HB + r_floor
	cmp HB + r_x			; x grows
	sta HB + r_x
	bcs to_on
	inc HB + r_x + 2
	jmp .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("wall_right_%d_%d", P, H)):
	cmp HB + r_low
	bcs to_outside
	lda HB + r_floor
	cmp HB + r_x
	beq to_outside			; just beside it: no touch
	sta HB + r_x
	bcc :+
	dec HB + r_x + 2
	clc
:	jmp .ident(.sprintf("next_%d_%d", P, H))
.ident(.sprintf("same_pushed_%d_%d", P, H)):
	SAME_PLACE H, to_no
	sec				; how far the wall puts it, and to which side
	lda HB + r_floor
	sbc HB + r_x
	bmi to_left
	clc
	adc HB + r_x
	sta HB + r_x
	bcc :+
	inc HB + r_x + 2
	clc
:	jmp .ident(.sprintf("next_%d_%d", P, H))
to_left:	clc
	adc HB + r_x
	sta HB + r_x
	bcs :+
	dec HB + r_x + 2
:	clc
	jmp .ident(.sprintf("next_%d_%d", P, H))
.endmacro

.macro WAYS P, REACH
	MODES P, 0
	SPECIAL P, 0
	STUBS P, 0
	QUICK P, 0, REACH
	QUICK P, 1, REACH
	jmp .ident(.sprintf("object_%d_0", P))
	STUBS P, 1
	SPECIAL P, 1
	MODES P, 1
.endmacro
	WAYS 0, REACH_X
	WAYS 1, REACH_FAR
	WAYS 2, REACH_X
	WAYS 3, REACH_NARROW
	SHOTS_NEAR 0
	SHOTS_NEAR 1
