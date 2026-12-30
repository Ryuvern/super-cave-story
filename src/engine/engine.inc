; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Everything a part of the engine needs. A file that reads records through D is assembled twice, with HALF = 0 and 128.
.p816
.smart -
.a16
.i16
.feature c_comments
.include "things.inc"
.include "time.inc"
.include "memory.inc"
.include "record.inc"
.include "show.inc"

KINDS		= 361		; types of objects
.ifndef TYPE_BANK
TYPE_BANK	= 0		; the bank of code that this file is assembled for: 0 = the engine's, 1 and up = a bank of types (bank.s)
.endif
SPRITES		= 504		; numbers of sprites: NXEngine has 493, tools/art/rectangles.py eleven more
ACT_HALF	= 2 * KINDS	; distance of the two copies in the table `acts`
ACT_WINDOW	= 4 * KINDS	; then 8 entries that change the window first
ACT_END		= ACT_WINDOW + 16
ACT_GONE	= ACT_END + 2	; and 2 more for an upper half: an object that is gone
ACT_BACK	= ACT_GONE + 4	; behind an object that acts alone, outside the walks: script.s

; What e_link says when the way to the next object is not the usual one: bit 15, which the walk sees at once, and a low byte
LINK_SAME_HALF	= $8080		; the next record is in the same half of its page
LINK_WINDOW	= $8004		; + 4 * window + 2 * half: another 8 KB
LINK_END	= $8014
LINK_LEVEL	= $8016		; for one moment, while after.s tests an object in a room with a level of water
LINK_WALLS	= $8018		; ... and while a routine has the walls of its own object tested (own_walls_0, own_walls_1: objects/shared_between.inc)

; The original's 512 places: objects of the map stand from 170 on, what is made during play from 256 on
LATE_PLACES	= 256
ALL_PLACES	= 512

; Routines that change a chain (list.s, step.s) work with DB = the bank of the records and D = the page of the engine's variables
LISTS		= places_free & $FF00
REC		= .loword(RECORDS)
PLACES		= .loword(PLACE_RECORDS)
; Who has r_pic = UNBORN_ROW, chained by r_tile; walk_act takes it away from all of them. In record 0, which is nobody's. 0 = nobody. Less than 0: no
; chain, but BORN_NONE = a new room without one (all have 0 and act in this step), BORN_ALL = look at every object
born_first	= RECORDS + r_tile
BORN_NONE	= $8000
BORN_ALL	= $FFFF
.assert .hibyte(t_8) = .hibyte(LISTS), error, "They reach their variables through the direct page"
.macro ENTER_LISTS			; 25 cycles, and 9 for LEAVE_LISTS. Changes A
	phb
	phd
	pea .loword(^RECORDS * $0101)
	plb
	plb
	lda #LISTS
	tcd
.endmacro
.macro LEAVE_LISTS			; keeps A, X, Y, C
	pld
	plb
.endmacro

; NEAR_MAP: what the 2 x 2 tiles from this one on look like
NEAR_MIXED	= 0		; slopes, currents, tiles $44, walls with water ...: test each tile
NEAR_FREE	= 0		; + 1 to NEAR_MOST: nothing there, nor in the tiles around, up to that distance
NEAR_FLOOR	= 64		; + distance: nothing above, plain blocks below, and so on to the left and right
NEAR_WATER	= 128		; + distance: water everywhere
NEAR_BLOCKS	= 192		; + a bit for each tile that is a plain block: 1 upper left, 2 right, 4 lower left, 8 right
NEAR_CURRENT	= 224		; + 4 * k + distance - 1: the same current everywhere, k = 0 to 3: attributes $80 to $83, 4 to 7: $A0 to $A3
NEAR_MOST	= 4		; Larger boxes save little, and a changed tile has to correct so many tiles around it

; A room with a level of water: what far from it means for an object and its box, and how far it may move until all boxes are made again.
; The difference has room for the 16 pixels that the walls can move an object
LEVEL_FAR	= 40 * MID
LEVEL_HOLDS	= 16 * MID

CLASS_CURRENT	= 42		; class_of (cells.s): from here on currents

; Contact with the player
PLAYER_SIDE	= 5 * PIXEL		; his hit box
PLAYER_TOP	= 8 * PIXEL
PLAYER_BOTTOM	= 8 * PIXEL
PLAYER_POINT	= 2 * PIXEL		; the box around his middle for everything that is not solid
REACH_X		= 38 * MID	; an object further away in x cannot touch him: 32 for its hit box, 5 for his, 1 to spare
REACH_FAR	= 136 * MID	; the same while wide_objects has SHAPE_VAST
REACH_Y		= 60 * MID
NARROW_X	= 12			; most rooms have only objects with hit boxes up to here, in pixels to each side from the middle
NARROW_Y	= 16
SHOT_REACH	= 40 * MID		; half of the widest object, 24, and half of the widest shot: the walk notes who is so near to one in x (pass.s)
REACH_NARROW	= (NARROW_X + 6) * MID		; then wide_objects is 0 and this is enough
REACH_NARROW_Y	= (NARROW_Y + 14) * MID		; 8 for his own, and up to 4 that an object which rests has fallen for a moment

; Events: what others do after the step. 16 bytes: kind, number, x (4), y (4), two arguments
EVENT_SIZE	= 16
EVENT_SPACE	= 64 * EVENT_SIZE
EVENT_KEPT	= 1 * EVENT_SIZE	; so much stays free for the player's hurt and death
EVENT_SOUND	= 1
EVENT_EFFECT	= 2
EVENT_NUMBER	= 3		; a rising number
EVENT_HURT	= 4		; the player lost life: stars, experience
EVENT_DEATH	= 5
EVENT_EXP	= 6
EVENT_AMMO	= 7
EVENT_HEAL	= 8		; p_hp has it already
EVENT_TILE	= 9		; a tile has changed: number = block, x and y its column and row
EVENT_QUAKE	= 10
EVENT_SHAKEN	= 11		; object "number" has shaken after a hit: its damage rises as a number, unless a shot of the same step hits it again

; The drawing's list of the objects that are shown only in part (src/sprites/cuts.s; src/sprites/draw.inc has the same places): object_cut writes both
CUT_ANY		= $41FFF6	; not 0: there may be some
CUT_LIST	= $41FFF8	; the handles of up to four, 0 = free
DARK_ASKED	= $4197C0	; not 0: one of the small cores beside the Undead Core goes dark, and its picture needs a colour (src/sprites/turns.s)
CUTS_MOST	= 4

GAME_CONTROL	= 2		; bits of game_flags
GAME_SCRIPT	= 4
PLAYER_ASKS	= 1		; and of p_flags
PLAYER_HIDDEN	= 2
PLAYER_ALIVE	= $80

; X = handle of the object in D. Changes A
.macro THIS_HANDLE
	tdc
	and #$1FFF
	ora window_base
	.if HALF
	ora #HALF
	.endif
	tax
.endmacro

; The end of an object's routine: on to the next one. 21 cycles.
.macro NEXT_OBJECT
	ldx e_go
	lda e_page
	tcd
	jmp (.loword(acts),x)
.endmacro

; The same for an object that ends itself with it: its record is free at once
.macro OBJECT_ENDS
	THIS_HANDLE
	jsr object_ends
	NEXT_OBJECT
.endmacro

; The same where the original calls 0x46F760: there the object becomes type 3, which nobody sees and which keeps its place in the list for 100 steps, so
; that what is made meanwhile stands behind it. The game gives the place back at once. The comparison build (-DPLACES_STAY=1,
; src/join/build.sh) keeps it: else the objects made later act in another order there and draw each other's random numbers
.macro OBJECT_VANISHES
	.ifdef PLACES_STAY
	THIS_HANDLE
	lda #TYPE_GONE
	jsr object_become
	NEXT_OBJECT
	.else
	OBJECT_ENDS
	.endif
.endmacro

; x or y moves by its speed. 25 cycles
.macro MOVE pos, speed
	.local @back, @done
	lda speed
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
.endmacro
; The same with the speed in A. 21 cycles
.macro MOVE_BY_A pos
	.local @back, @done
	cmp #0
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
.endmacro
.macro MOVE_X
	MOVE e_x, e_xspeed
.endmacro
.macro MOVE_Y
	MOVE e_y, e_yspeed
.endmacro

; Gravity, and up or down by the speed: the end of everything that falls and stands. 49 cycles in the air, 28 on a flat floor, 34 on
; another. The original lets an object that stands fall into its floor in each step and puts it back. Here it rests (MODE_RESTS): nothing is
; done, neither here nor in the second walk, and only who asks (contact, a new test of the walls) gets what would have come of it.
; A routine that uses this moves up and down only by it. To the sides it moves by e_xspeed, which has its value before this comes, or by
; hand behind REST_ENDS. Changes A, X
.macro FALL gravity, fastest
	.local @floor, @leaves, @ends, @falls, @first, @flat, @done
	ldx e_touch
	bmi @floor			; TOUCH_FLOOR
	lda e_yspeed
@falls:	clc
	adc #gravity
	cmp #(fastest) + 1
	bmi :+
	lda #fastest
:	sta e_yspeed
	MOVE_Y
	bra @done
@first:	lda #0				; may it rest from now on?
	cpx #MODE_ON_FLOOR
	beq @flat
	cpx #MODE_SAME_STANDS
	bne @falls
	lda #gravity
	jsr .ident(.sprintf("rest_begins_%d", HALF / RECORD_SIZE))
	bcs @done
	lda #0
	bra @falls
@flat:	stz e_mode
	lda #FALLS_INTO
	sta e_box_h
	lda #gravity
	sta e_floor
	bra @done
@leaves:
	ldx e_mode
	bne @falls
	ldx e_floor
	beq @falls			; no walls count for it
@ends:	REST_ENDS
	lda e_yspeed
	bra @falls
@floor:	lda e_yspeed
	bne @leaves
	ldx e_mode
	bne @first
	ldx e_floor
	beq @falls			; no walls count for it
	bpl @done
	ldx e_xspeed
	bne @ends
@done:
.endmacro
; FALL that also tells the drawing (HOLD) when it begins to move up and down and when it stands. `hold` = a routine of the file that is
; HOLD_BY_SPEED and rts. 5 cycles more than FALL in the air, none while it rests or walks on a flat floor, about 15 where it can not rest (on
; slopes and blocks of other kinds). Changes A, X, Y
.macro FALL_HELD gravity, fastest, hold
	.local @floor, @leaves, @begins, @falls, @first, @flat, @lands, @tries, @level, @stays, @done
	ldx e_touch
	bmi @floor			; TOUCH_FLOOR
	lda e_yspeed
	cmp #gravity
	beq @begins			; the floor has ended under it in the step before, or it was at rest in the air
@falls:	clc
	adc #gravity
	cmp #(fastest) + 1
	bmi :+
	lda #fastest
:	sta e_yspeed
	MOVE_Y
	jmp @done
@leaves:				; it stood, and its routine has given it a speed
	ldx e_mode
	bne :+
	ldx e_floor
	beq :+				; no walls count for it
	REST_ENDS
:	jsr hold
	lda e_yspeed
	bra @falls
@begins:
	jsr hold
	lda #gravity
	bra @falls
@floor:	lda e_yspeed
	bne @leaves
	ldx e_mode
	bne @first
	ldx e_floor
	beq @tries			; no walls count for it
	bpl @done
	ldx e_xspeed
	beq @done
	REST_ENDS
@tries:	lda e_touch			; along a slope it goes up or down without a speed
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	beq @level
	lda e_xspeed
	beq @level
	HOLD HOLD_ACROSS | HOLD_DOWN
	bra @stays
@level:	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #HOLD_DOWN
	beq @stays
	jsr hold			; e_yspeed is 0
@stays:	lda #0
	jmp @falls
@first:	cpx #MODE_ON_FLOOR		; may it rest from now on?
	beq @flat
	cpx #MODE_SAME_STANDS
	bne @tries
	lda #gravity
	jsr .ident(.sprintf("rest_begins_%d", HALF / RECORD_SIZE))
	bcs @lands
	bra @tries
@flat:	stz e_mode
	lda #FALLS_INTO
	sta e_box_h
	lda #gravity
	sta e_floor
@lands:	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #HOLD_DOWN
	beq @done
	jsr hold
@done:
.endmacro
; The quick half of FALL alone, for the most frequent way through a routine: goes to `no`, where FALL and the ways to the sides are, when
; it does not rest already. 26 cycles. Changes A, X
.macro IF_RESTS no
	lda e_touch
	bpl no
	lda e_mode
	ora e_yspeed
	ora e_xspeed
	bne no
	ldx e_floor
	beq no
.endmacro
; An object that rests does so no longer. Changes A, X
.macro REST_ENDS
	jsr .ident(.sprintf("rest_ends_%d", HALF / RECORD_SIZE))
.endmacro

; The walls have to be tested anew: after a change of x or y by hand that is no movement this is not needed, but after a change of
; BIT_NO_WALLS, BIT_PASS_44, e_size or the hit box it is.
.macro VOID_BOX
	stz e_box_w
.endmacro

; Goes on only while |e_x - p_x| < distance, otherwise to `no`. The original: (x - d) < p.x && (x + d) > p.x. The same for y.
; The second bytes decide, 13 cycles; the lowest ones only when the difference is just the distance.
.macro WITHIN pos, player, distance, no
	lda pos + 1
	sec
	sbc player + 1
	WITHIN_2 pos, player, distance, distance, no
.endmacro
; The same with the difference of the second bytes in A and its flags: -left < e_x - p_x < right
.macro WITHIN_2 pos, player, left, right, no
	.local @yes, @below
	bmi @below
	cmp #.loword((right) / 256)
	bcc @yes
	bne no
	sep #$20
	.a8
	lda pos
	cmp player
	rep #$20
	.a16
	bcc @yes
	bra no
@below:	cmp #.loword(-((left) / 256))
	bcc no
	bne @yes
	sep #$20
	.a8
	lda player
	cmp pos
	rep #$20
	.a16
	bcs no
@yes:
.endmacro

; The entries of the table `acts` for the types, as the bank of code TYPE_BANK has them: a routine of this bank, or the way to one in
; another bank (to_n_h: a jml), or act_none
.macro KIND_ENTRIES
.repeat 2, H
.repeat KINDS, N
	.ifdef .ident(.sprintf("KIND_%d", N))
		.if .ident(.sprintf("KIND_%d_BANK", N)) = TYPE_BANK
	.word .loword(.ident(.sprintf("KIND_%d_%d", N, H)))
		.else
	.word .loword(.ident(.sprintf("to_%d_%d", N, H)))
		.endif
	.elseif TYPE_BANK
	.word .loword(.ident(.sprintf("none_here_%d", H)))
	.else
	.word .loword(.ident(.sprintf("act_none_%d", H)))
	.endif
.endrepeat
.endrepeat
.endmacro
; The ways from this bank's table into the other banks
.macro KIND_WAYS
.repeat 2, H
.repeat KINDS, N
	.ifdef .ident(.sprintf("KIND_%d", N))
		.if .ident(.sprintf("KIND_%d_BANK", N)) <> TYPE_BANK
.ident(.sprintf("to_%d_%d", N, H)):
	jml .ident(.sprintf("KIND_%d_%d", N, H))
		.endif
	.endif
.endrepeat
.endrepeat
.endmacro

.global list_open, object_listed, nobody_listed, list_linked, listed_place		; the loader's (src/room/room.s)
.global acts, walk_act, act_end, list_start, list_sweep, step_sweep, shake_clean, engine_start, engine_forgets, engine_step, engine_stands, walk_after, after_done, make_maps, solid_soft
.global ride_x : far, ride_y : far, ride_last : far	; view.s: whom he stands on, or who holds him from the side, in this step: handles, 0 = nobody. 60 steps only
.global solid_hard, walls_cells, free_3, free_3_slopes, free_upright, free_moving, mixed_tiles, mixed_big
.global kind_data, whole_steps, class_of, current_touch, stream_of, place_player, link_0, link_1, frandom_between, act_back, obj_state, obj_change, obj_delete, obj_delete_type, obj_unborn, obj_move
.global pool_unborn : far
.global obj_type_lives, object_acts, find_pictures, seen, pool_step, pool_clear, pool_new, pool_burst, pool_delete, pool_kind_of, rest_start, rest_wake, rest_look
; What a type's routine may call in the engine. In a bank of types each of these names is a gate of the file itself (objects.s, gates.inc)
.if TYPE_BANK = 0
.macro GATE name
	.global name
.endmacro
.macro GATE_PART name
	.global name
.endmacro
.macro GATE_WALK name
	.global name
.endmacro
.include "gates.inc"
.delmacro GATE
.delmacro GATE_PART
.delmacro GATE_WALK
.endif
.if STEPS <> 50
.global step50, steps_left
.global cam_x		; the picture's left edge, whole pixels: who is far beside it need not be shown between two steps
.global between_parts : far	; random.s
.endif
.global sine : far
.repeat 2, H
	.global .ident(.sprintf("outside_%d", H)), .ident(.sprintf("special_%d", H)), .ident(.sprintf("near_%d", H)), .ident(.sprintf("near_wide_%d", H)), .ident(.sprintf("level_done_%d", H)), .ident(.sprintf("walls_done_%d", H))
	.global .ident(.sprintf("act_none_%d", H))
.endrepeat
