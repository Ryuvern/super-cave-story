; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for a routine that keeps the original's own steps and shows the place between two of them.
;
; In a frame that counts such a routine does the original's step, with the original's speeds, pulls and limits as they are, for the place where
; the original has it now. Then it moves back by a part of its speed: after frame k of a group of six, 5k/6 steps have gone by, so the
; place is k/6 of the last step before the one of step k. The frame that does not count brings what is left. So at the end of each group it is
; just where the original is, to 1/512 pixel, whatever the pull is: a swing keeps its width, its time and its growth for ever, a jump its height.
; e_x and e_y are what is seen, and what hits; the speeds are the original's and not 5/6 of them.
;
;	; BETWEEN x=name y=name		a line of the head: the fields of the type that keep the rest of each direction (2 bytes)
;	BETWEEN_BEGINS xrest, yrest	the routine's first line. A frame without a tick ends here, with what is left of the last step, in 90 cycles; one
;					with a tick goes on at the original's place. Either may be left out (BETWEEN_BEGINS , yrest). 19 to 21 cycles for each
;	BETWEEN_ENDS xrest, yrest	its end: back by the part of e_xspeed and e_yspeed that nobody has seen yet, and to the next object; not when it is far beside
;					the picture, or in a crowd (OUT_OF_SIGHT). 46 cycles, and
;					45 to 50 for each direction. Changes X
;	BETWEEN_BEGINS xrest, yrest, WALLS	... for one that walls stop: what was left ends at the wall that it has touched. Not in the frame without a tick: there
;					it goes into the wall once more, so that the next step still finds it there. 7 to 32 cycles more
;	BETWEEN_ENDS xrest, yrest, STANDS	... for one that falls with FALL, stands and jumps: from its floor it goes all of a step at once. Only what comes to the same
;					place in each frame can rest there (after.s), and a slope holds what does not leave it at once. 7 to 20 cycles more
;	SHOWN_WAY pos, rest		... for one direction that did not go by its speed: A = its way in this step, with its flags
;	SHOWN_HALF pos, speed, rest	... for one that moves by half of its speed while it shakes (e_shaking), rounded towards 0
; The single pieces are WHERE_IT_IS, BETWEEN_PART, SHOWN, LAST_PART. At 50 steps they are nothing. All change A.
.ifndef BETWEEN_WORDS
BETWEEN_WORDS	= 1
WALLS		= 1
STANDS		= 1
; WHERE_IT_IS: back from the place that is shown to the one where the original has it. `rest` stays as it is.
; Out:     A = the lower word of the place.
; Changes: A.
.macro WHERE_IT_IS pos, rest
	.if STEPS <> 50
	.local @back, @done
	lda rest
	bmi @back
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@back:	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
	.endif
.endmacro
; BETWEEN_PART: the first factor of what follows, half of 65,536 * k/6; it stays in the multiplier from one product to the next.
; Changes: A, X.
.macro BETWEEN_PART
	.if STEPS <> 50
	lda steps_left			; 4 in the first frame of a group, 0 in the fifth
	asl a
	tax
	lda f:between_parts,x
	sta FACTOR_1
	.endif
.endmacro
; SHOWN_WAY: the place goes back by the part k/6 of this step's way, and `rest` keeps that part.
; In:      A = the way, between -$3FFF and $3FFF, with its flags; BETWEEN_PART before, and nothing else multiplied since.
; Changes: A.
.macro SHOWN_WAY pos, rest
	.if STEPS <> 50
	.local @back, @done
	bmi @back
	asl a
	sta FACTOR_2
	lda pos				; while it multiplies
	sec
	sbc PRODUCT + 2
	sta pos
	lda PRODUCT + 2
	sta rest
	bcs @done
	dec pos + 2
	bra @done
@back:	asl a
	sta FACTOR_2
	lda pos
	sec
	sbc PRODUCT + 2
	sta pos
	lda PRODUCT + 2			; never 0 here
	sta rest
	bcc @done
	inc pos + 2
@done:
	.endif
.endmacro
; SHOWN: the same for a direction that went by `speed`.
.macro SHOWN pos, speed, rest
	.if STEPS <> 50
	lda speed
	SHOWN_WAY pos, rest
	.endif
.endmacro
; SHOWN_HALF: the same for one that went by half of `speed` while it shakes. The half is rounded towards 0 as in the original.
.macro SHOWN_HALF pos, speed, rest
	.if STEPS <> 50
	.local @whole, @way
	lda e_shaking
	beq @whole
	lda speed
	bpl :+
	inc a
:	cmp #$8000
	ror a
	bra @way
@whole:	lda speed
@way:	SHOWN_WAY pos, rest
	.endif
.endmacro
; LAST_PART: the frame without a tick: what is left of the last step is walked, and nothing is left. Changes A.
.macro LAST_PART pos, rest
	.if STEPS <> 50
	.local @done
	lda rest
	beq @done
	stz rest
	MOVE_BY_A pos
@done:
	.endif
.endmacro
; WALL_STOPS: a wall that the shown place has touched ends what was left in that direction: `xrest` or `yrest` = 0. Changes A.
.macro WALL_STOPS xrest, yrest
	.if STEPS <> 50
	.local @done, @y
	lda e_touch
	beq @done
	lda e_bits			; what touched it last, says e_touch as long as no walls count for it
	and #BIT_NO_WALLS
	bne @done
	lda e_touch
	.ifnblank xrest
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq @y
	stz xrest
@y:
	.ifnblank yrest
	lda e_touch
	.endif
	.endif
	.ifnblank yrest
	and #TOUCH_UP | TOUCH_FLOOR
	beq @done
	stz yrest
	.endif
@done:
	.endif
.endmacro
; BETWEEN_BEGINS: the first line of a routine, see above. In a frame without a tick it does not come back. Changes A.
.macro BETWEEN_BEGINS xrest, yrest, walls
	.if STEPS <> 50
	.local @counts
	lda step50
	bne @counts
	.ifnblank xrest
	LAST_PART e_x, xrest
	.endif
	.ifnblank yrest
	LAST_PART e_y, yrest
	.endif
	NEXT_OBJECT
@counts:
	.ifnblank walls
	WALL_STOPS xrest, yrest
	.endif
	.ifnblank xrest
	WHERE_IT_IS e_x, xrest
	.endif
	.ifnblank yrest
	WHERE_IT_IS e_y, yrest
	.endif
	.endif
.endmacro
; OUT_OF_SIGHT: is it so far beside the picture that nobody sees it, or are so many so near that nobody is shown between two steps (step.s)? Then on
; at `far`.
; RIDDEN: Quote may stand on it and goes 5/6 of its speeds in every frame, so it is shown between two steps in any crowd.
; Changes: A, and without RIDDEN sight_count, which goes down by 1 for each one that is near.
; Cost:    28 cycles, 18 when it is far.
.macro OUT_OF_SIGHT far, ridden
	.local @near, @far
	.ifnblank ridden
	lda a:cam_x
	asl a
	adc #2 * 256 + SIGHT
	.else
	lda a:sight_from
	.endif
	sec
	sbc e_x + 1
	cmp #SIGHT_WIDE
	bcc @near
@far:	jmp far
@near:
	.ifblank ridden
	dec a:sight_count
	bmi @far
	.endif
.endmacro
; BETWEEN_ENDS: the last line of a routine, see the list above. Ends the routine.
.macro BETWEEN_ENDS xrest, yrest, stands
	.if STEPS <> 50
	.local @far
	OUT_OF_SIGHT @far
	.endif
	BETWEEN_SHOWS {xrest}, {yrest}, stands
	.if STEPS <> 50
@far:	.ifnblank xrest
	stz xrest
	.endif
	.ifnblank yrest
	stz yrest
	.endif
	NEXT_OBJECT
	.endif
.endmacro
; BETWEEN_SHOWS: BETWEEN_ENDS for one that is shown between two steps wherever it is. Ends the routine.
.macro BETWEEN_SHOWS xrest, yrest, stands
	.if STEPS <> 50
	.local @falls, @done
	.endif
	BETWEEN_PART
	.ifnblank xrest
	SHOWN e_x, e_xspeed, xrest
	.endif
	.ifnblank yrest
	.if STEPS <> 50
	.ifnblank stands
	ldy e_touch
	bpl @falls
	lda e_yspeed
	bpl :+
	lda #0
:	sta yrest
	bra @done
@falls:
	.endif
	SHOWN e_y, e_yspeed, yrest
@done:
	.endif
	.endif
	NEXT_OBJECT
.endmacro
; The exact way for who meets walls: the routine has them tested itself, at the original's place and in the original's step, so that a bounce, a
; landing or a jump comes in the original's step, however little of it is seen yet. While it flies BIT_NO_WALLS keeps the second walk away from what
; is seen; on a floor, without a speed across, the second walk does it as always, and there it can rest. It lands and jumps by itself: e_touch is
; the original's in each frame that counts.
;	FLIES_BEGINS xrest, yrest	the first line, like BETWEEN_BEGINS. A type without a way across still gives both
;	FLIES_ENDS xrest, yrest		the end; its way is what the place says, so speeds do not matter here. The routine goes nowhere further than 31 pixels in
;					a step without setting way_from_x, way_from_y to its new place
;	FLIES_ENDS xrest, yrest, FREE	... for one that never stands: always in the air
;	FLIES_ENDS xrest, yrest, FREE or nothing, @shown	... and @shown is the way out for a state in which no walls count for it (that state is its own business: at 60 steps
;					BIT_NO_WALLS says nothing about it). When walls count again, BITS_OFF BIT_NO_WALLS lets them be tested at once
;	FLIES_BEGINS xrest, yrest, SPEEDS and FLIES_ENDS xrest, yrest, FREE, , SPEEDS	... for one that goes by e_xspeed and e_yspeed in each step and of which
;					many are there at once: 50 cycles less. What else moves it is no way, but there at once
;	FLIES_ENDS xrest, yrest, , , , RIDDEN	... for one that carries Quote (OUT_OF_SIGHT). A BETWEEN type that does: BETWEEN_SHOWS for BETWEEN_ENDS
; **Who is far beside the picture** does the original's steps as they are: nothing is shown between two of them, and its walls are tested by the second walk, as
; at 50 steps. That costs some 50 cycles instead of 250, and every sixth frame has it where the original's is, too.
;	way_from_x, way_from_y	where the original had it before this step, the lower words (memory.inc)
FREE		= 1
SPEEDS		= 1
RIDDEN		= 1
; PUT_X, PUT_Y: behind the sta e_x or sta e_y of a routine that puts it to another place, which is no way: there it is at once. In: A = the lower
; word of the place. 4 cycles.
.macro PUT_X
	.if STEPS <> 50
	sta way_from_x
	.endif
.endmacro
.macro PUT_Y
	.if STEPS <> 50
	sta way_from_y
	.endif
.endmacro
; FLIES_NO_MORE: it becomes another type in this step, whose routine knows nothing of this: walls count for it again. Then NEXT_OBJECT, not
; FLIES_ENDS. Changes A.
.macro FLIES_NO_MORE
	.if STEPS <> 50
	lda e_bits
	and #.loword(~BIT_NO_WALLS)
	sta e_bits
	stz e_box_w
	stz e_box_h
	lda #MODE_AT_FLOOR
	sta e_mode
	.endif
.endmacro
; What all types with these words have in common stands once for each file of them that is assembled (objects.s, behind the routines): the banks of the
; types' routines are nearly full, and a jump costs 3 cycles. Three pieces:
.macro NOTHING_LEFT			; jmp nothing_left: a frame that does not count, and nothing is left of the last step
	lda e_touch			; It stands, or it is out of sight. What touched it in the last step has to be there in the next one, whatever
	beq @next			; the second walk would find where it is now; only in a plain box or at rest on a floor (MODE_RESTS) that stays by itself
	lda e_mode
	beq @next
	lda e_bits
	ora #BIT_NO_WALLS
	sta e_bits
@next:	NEXT_OBJECT
.endmacro
.macro WALLS_LATER			; jmp walls_later: its walls are the business of the engine's second walk again, and on to the next object
	lda e_bits
	bit #BIT_NO_WALLS
	beq @next
	and #.loword(~BIT_NO_WALLS)
	sta e_bits
	lda e_mode			; a box in the air is one for both, but not that of who has no walls
	ora e_touch
	bne @new
	lda e_box_x
	cmp #$8000
	bne @next
@new:	stz e_box_w			; no box: its walls are tested in this frame
	stz e_box_h
	lda #MODE_AT_FLOOR
	sta e_mode
@next:	NEXT_OBJECT
.endmacro
.macro WALLS_TESTED			; jsr walls_tested: the engine tests its walls at once, and no mode is left
	.local @tests, @tested, @new, @done
	lda e_box_w
	beq @new
@tests:	jsr .ident(.sprintf("own_walls_%d", HALF / RECORD_SIZE))
@tested:
	lda e_mode			; a mode is for who comes to that place, and what is seen is another one
	beq @done
	lda #MODE_AT_FLOOR		; FALL_HOLDS sees by a mode that it has just landed; in this box nobody asks for it
	sta e_mode
	stz e_floor
	lda #$8000
	sta e_box_x
	sta e_box_y
	lda #$FFFF
	sta e_box_w
	sta e_box_h
@done:	rts
; It is new: ten pieces of a stone and the experience of a dead one begin at one place, so the box of the last new one of its type often holds for
; it, too. 60 cycles for 500
@new:	lda e_type
	cmp a:found_type
	bne @first
	lda e_x + 1
	sec
	sbc a:found_box_x
	cmp a:found_box_w
	bcs @first
	lda e_y + 1
	sbc a:found_box_y
	cmp a:found_box_h
	bcs @first
	lda a:found_box_x
	sta e_box_x
	lda a:found_box_y
	sta e_box_y
	lda a:found_box_w
	sta e_box_w
	lda a:found_box_h
	sta e_box_h
	stz e_touch
	stz e_mode
	rts
@first:	jsr .ident(.sprintf("own_walls_%d", HALF / RECORD_SIZE))
	lda e_mode
	bne @tested
	lda e_box_x
	cmp #$8000			; the box of who has no walls
	beq @done
	lda e_touch
	bne @done
	lda water_moves			; a level that moves asks each one for itself
	bne @done
	lda e_box_x
	sta a:found_box_x
	lda e_box_y
	sta a:found_box_y
	lda e_box_w
	sta a:found_box_w
	lda e_box_h
	sta a:found_box_h
	lda e_type
	sta a:found_type
	rts
.endmacro
; FLIES_BEGINS: the first line of a routine, see above. In a frame without a tick it does not come back; in one with a tick the place is the
; original's, and way_from_x, way_from_y are that place (not with SPEEDS). Changes A.
.macro FLIES_BEGINS xrest, yrest, speeds
	.if STEPS <> 50
	.local @counts, @still, @known, @stays
	lda step50
	bne @counts
	lda xrest
	ora yrest
	beq @stays
	LAST_PART e_x, xrest
	LAST_PART e_y, yrest
	NEXT_OBJECT
@stays:	jmp nothing_left
@counts:
	.ifnblank speeds
	WHERE_IT_IS e_x, xrest
	WHERE_IT_IS e_y, yrest
	.else
	lda xrest
	ora yrest
	beq @still
	WHERE_IT_IS e_x, xrest		; A = the lower word of it
	sta way_from_x
	WHERE_IT_IS e_y, yrest
	sta way_from_y
	stz xrest
	stz yrest
	bra @known
@still:	lda e_x
	sta way_from_x
	lda e_y
	sta way_from_y
@known:
	.endif
	.endif
.endmacro
; WALLS_HERE: e_touch is the original's for the place where the original has it, whatever the engine's second walk does: from now on that leaves the
; object alone (BIT_NO_WALLS).
; Changes: all that own_walls changes (after.s) when the box does not hold any more, else A.
.macro WALLS_HERE
	.local @tests, @tested, @known
	lda e_bits
	bit #BIT_NO_WALLS
	bne @known
	ora #BIT_NO_WALLS
	sta e_bits
	lda e_touch			; what the second walk has found is right for both only in the air
	bne @tests
@known:	lda e_mode			; in a box without a mode nothing changes
	bne @tests
	lda e_x + 1
	sec
	sbc e_box_x
	cmp e_box_w
	bcs @tests
	lda e_y + 1
	sbc e_box_y
	cmp e_box_h
	bcs @tests
	lda e_box_x
	cmp #$8000			; the box of who has no walls
	bne @tested
@tests:	jsr walls_tested
@tested:
.endmacro
; WAY_SHOWN: back by the part of this step's way (from way_from_x, way_from_y to here) that nobody has seen yet. Changes A, X.
.macro WAY_SHOWN xrest, yrest
	.local @up, @x_stays
	BETWEEN_PART
	lda e_x
	sec
	sbc way_from_x
	beq @x_stays
	SHOWN_WAY e_x, xrest
@x_stays:
	lda e_y
	sec
	sbc way_from_y
	beq @up
	SHOWN_WAY e_y, yrest
@up:
.endmacro
; FLIES_ENDS: the last line of a routine, see above. Ends it on every way.
.macro FLIES_ENDS xrest, yrest, free, shown, speeds, ridden
	.if STEPS <> 50
	.local @flies, @later
	.ifblank free
	lda e_touch			; it stands, or falls into its floor to be put back: that is the second walk's
	bpl @flies
	lda e_yspeed
	bmi @flies
	lda e_xspeed			; who runs on it goes on by himself
	bne @flies
	jmp @later
@flies:	.endif
	OUT_OF_SIGHT @later, ridden
	WALLS_HERE
	.ifnblank shown
shown:	.endif
	.ifnblank speeds
	BETWEEN_SHOWS xrest, yrest
	.else
	WAY_SHOWN xrest, yrest
	NEXT_OBJECT
	.endif
@later:
	.ifnblank speeds
	stz xrest
	stz yrest
	.endif
	jmp walls_later
	.else
	NEXT_OBJECT
	.endif
.endmacro
.endif
