; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What stops Quote, and the water, spikes and currents that he touches: 0x417E40. The original tests the four tiles around his
; middle one after another, each with the place that the one before has left him. So does this, but it finds out only once per place on the map what
; the four are, and has a way of its own for each of the usual cases.
; SA-1, A and X 16 bits, DB = 0. step_player_walls is entered with D = 0; all others here run with D = PLAYER_PAGE. A and X are lost unless a line
; says otherwise. What a tile does to him keeps Y: there the slow way has its place in the list of tests.
; Two words come back in every routine: rx, ry = he relative to the middle of the upper left one of the four tiles, 1/512 pixel. wall_left,
; wall_right, head_16, feet_0 and put_y move them together with p_x or p_y. In the slow way ry has BIAS pixels more.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.if STEPS = 60
.segment "BWREST2" : far
head_at:	.res 2			; `steps` when he touched a ceiling last, rising
.endif
.segment "ENGINE"

HEAD_AWAY	= 20			; steps
RIM		= 2 * MID_TILE		; the map's rim, so that no tile has a negative number
INSIDE		= TILE - 1
OUTSIDE		= .loword(-TILE)

; Classes of tiles. The low half is what stops or carries him, the upper bit is water. Tests for the slow way in this order
CLASS_BLOCK	= 1
CLASS_SLOPES	= 2			; $50 to $57
CLASS_SPIKES	= 10
CLASS_WET_SPIKES = 11
CLASS_CURRENTS	= 12			; left, up, right, down
CLASS_WATER	= 16
TESTS		= 17			; the last one is the water's

; Special ways behind the 16 of plain blocks
WAY_UNDER	= 2 * 16		; water everywhere
WAY_UNDER_FLOOR	= 2 * 17		; water above blocks
WAY_SURFACE	= 2 * 18		; water below
WAY_MIXED	= 2 * 19

.macro TOUCHES bits
	lda #bits
	tsb <p_touch
.endmacro

; ---------------------------------------------------------------- the tests
; rx, ry: he relative to the middle of the upper left tile. Every macro is for the tile tx, ty (0 or 1). bias: pixels that ry has more,
; 0 for the plain blocks, 16 in the slow way, where a slope can move him out of the four tiles and ry must not get negative.
BIAS		= 16

; INSIDE_OF value, low, high, no: goes on only while low < value < high
.macro INSIDE_OF value, low, high, no
	lda value
	cmp #(low) + 1
	bcc no
	cmp #(high)
	bcs no
.endmacro

; The far edge of an opening one tile high (SLOT_SHARE): the wall of the block tx, ty has him, he moves towards the end of
; that wall and into it and is past the end by no more than SLOT_SHARE / 64 of this step's way, the tile behind that end is free and the one behind it is a
; block again. Then this wall lets him pass, as if the step had ended that much earlier. Not at the mouth of a passage, whose floor is his
; own: there he rises out of the opening in the second step of every jump, and the original sends him back to the wall's face as well.
; And only when it helps: he is so far in that this step's test of his head or his feet puts him into the opening (more than 3 pixels). Else he
; would only be shown inside the wall for a step. No limit for his speed: with 1.5 times $180 he misses from two starts of a run.
; Only a wall that has him within SLOT_MOST of its end looks further, so a step beside a plain wall costs one comparison more.
.macro TOWARDS tx, wall
	lda <rx
	.if (tx) = 0
	cmp #10 * PIXEL
	bcs wall
	lda <p_xspeed
	bpl wall
	.else
	cmp #6 * PIXEL + 1
	bcc wall
	lda <p_xspeed
	bmi wall
	beq wall
	.endif
.endmacro
SLOT_MOST	= (S_5FF >> TO_UNIT) * SLOT_SHARE / 64 + 1
.macro OPENING tx, ty, bias, wall, no_wall
	.local inside
	lda <ry
	.if (ty) = 0
	cmp #(12 + (bias)) * PIXEL - SLOT_MOST
	bcc wall
	lda <p_yspeed
	bpl wall			; he does not leave it upwards
	TOWARDS tx, wall
	jsr share_of_way
	eor #$FFFF
	sec
	adc #(12 + (bias)) * PIXEL	; where the wall ends for him now
	cmp <ry
	beq inside
	bcs wall
inside:
	.if (bias) <> 0			; the fast ways know that the other tile of this column is free
	lda #2
	jsr .ident(.sprintf("block_at_%d", tx))
	bne wall
	.endif
	lda #4				; two rows below the upper one of the four: the block under the opening
	jsr .ident(.sprintf("block_at_%d", 1 - (tx)))
	bne wall			; beside it is his own floor: the mouth of a passage, where he jumps on the opening's height
	lda #4
	.else
	cmp #(4 + (bias)) * PIXEL + 1 + SLOT_MOST
	bcs wall
	lda <p_yspeed
	bmi wall
	beq wall
	TOWARDS tx, wall
	jsr share_of_way
	clc
	adc #(4 + (bias)) * PIXEL
	cmp <ry
	bcc wall
	.if (bias) <> 0
	lda #0
	jsr .ident(.sprintf("block_at_%d", tx))
	bne wall
	.endif
	lda #.loword(-2)		; the row above them
	.endif
	jsr .ident(.sprintf("block_at_%d", tx))
	cmp #CLASS_BLOCK
	beq no_wall
.endmacro

; A block. opening: the other tile of its column, among the four, is free (the slow way does not know and asks)
.macro BLOCK tx, ty, bias, opening
	.local no_wall, no_head, done, wall
	.if (bias) = 0
	lda <ry
	.if (ty) = 0
	cmp #12 * PIXEL
	bcs no_wall
	.else
	cmp #4 * PIXEL + 1
	bcc no_wall
	.endif
	.else
	INSIDE_OF ry, (16 * (ty) + (bias) + (-12)) * PIXEL, (16 * (ty) + (bias) + (12)) * PIXEL, no_wall
	.endif
	.if (tx) = 0
	INSIDE_OF rx, 5 * PIXEL, 13 * PIXEL, no_wall
	.if SLOT_SHARE > 0 && (opening)
	OPENING tx, ty, bias, wall, no_wall
	.endif
wall:	jsr wall_left
	.else
	INSIDE_OF rx, 3 * PIXEL, 11 * PIXEL, no_wall
	.if SLOT_SHARE > 0 && (opening)
	OPENING tx, ty, bias, wall, no_wall
	.endif
wall:	jsr wall_right
	.endif
no_wall:
	lda <rx
	.if (tx) = 0
	cmp #10 * PIXEL
	bcs done
	.else
	cmp #6 * PIXEL + 1
	bcc done
	.endif
	lda <ry
	.if (bias) = 0
	.if (ty) = 0
	cmp #8 * PIXEL + 1			; his head below the middle of the block; 16 is just below it
	bcc done
	cmp #16 * PIXEL
	bcs done
	jsr head_16
	.else
	cmp #1				; his feet in its upper half
	bcc done
	cmp #8 * PIXEL
	bcs done
	jsr feet_0
	.endif
	.else
	cmp #(16 * (ty) + (bias) + (8)) * PIXEL + 1
	bcc no_head
	cmp #(16 * (ty) + (bias) + (16)) * PIXEL
	bcs done
	lda #(16 * (ty) + (bias) + (16)) * PIXEL
	jsr put_y
	jsr head
	bra done
no_head:
	.if (ty) = 0
	cmp #1
	bcc done
	.else
	cmp #(16 * (ty) + (bias) + (-16)) * PIXEL + 1
	bcc done
	.endif
	cmp #(16 * (ty) + (bias) + (-8)) * PIXEL
	bcs done
	lda #(16 * (ty) + (bias) + (-16)) * PIXEL
	jsr put_y
	jsr feet
	.endif
done:
.endmacro

; A slope, attribute $50 + kind: 0 to 3 ceilings, 4 to 7 floors. Its line goes through the tile's middle + 4 or - 4 pixels, half a pixel
; for each pixel sideways. The original halves the distance from the tile's middle towards 0.
.macro SLOPE kind, tx, ty
	.local done, offset, falls
	.if kind = 0 || kind = 3
	offset = 12			; where his middle is when he touches it at the tile's middle
	.elseif kind = 1 || kind = 2
	offset = 4
	.elseif kind = 4 || kind = 7
	offset = -12
	.else
	offset = -4
	.endif
	falls = (kind = 2 || kind = 3 || kind = 4 || kind = 5)	; y grows with x
	.if kind >= 4
	lda #.ident(.sprintf("TOUCH_%d", 50 + kind))
	tsb <p_touch
	.endif
	.if (tx) = 0
	lda <rx
	cmp #8 * PIXEL
	bcs done
	lsr a				; half the distance, >= 0
	.else
	lda #16 * PIXEL
	sec
	sbc <rx
	cmp #8 * PIXEL
	bcs done
	lsr a				; its amount: he is left of the middle
	.endif
	.if ((tx) = 0) = falls
	clc
	adc #(16 * (ty) + (BIAS) + (offset)) * PIXEL
	.else
	eor #$FFFF
	sec
	adc #(16 * (ty) + (BIAS) + (offset)) * PIXEL
	.endif
	sta <bx				; there he belongs
	.if kind < 4
	lda <ry
	cmp <bx
	bcs done
	cmp #(16 * (ty) + (BIAS) + (-16)) * PIXEL + 1
	bcc done
	lda <bx
	jsr put_y
	jsr head
	.else
	lda <ry
	cmp #(16 * (ty) + (BIAS) + (16)) * PIXEL
	bcs done
	cmp <bx
	beq done
	bcc done
	lda <bx
	jsr put_y
	jsr feet
	.if kind < 6
	TOUCHES TOUCH_SLOPE_R
	.else
	TOUCHES TOUCH_SLOPE_L
	.endif
	.endif
done:
.endmacro

; NEAR_TILE: goes to `no` unless he is less than dx from the tile's middle sideways, and between up and down of it, all in pixels
.macro NEAR_TILE tx, ty, dx, up, down, no
	lda <rx
	.if (tx) = 0
	cmp #dx * PIXEL
	bcs no
	.else
	cmp #(16 - (dx)) * PIXEL + 1
	bcc no
	.endif
	INSIDE_OF ry, (16 * (ty) + (BIAS) + (up)) * PIXEL, (16 * (ty) + (BIAS) + (down)) * PIXEL, no
.endmacro

; ---------------------------------------------------------------- what a hit does
; They ask p_xspeed and p_yspeed, not the finer speeds: an object may have changed those since his step.

; wall_left: a wall on his left puts him 13 pixels from the middle of its tile. When he goes into it his speed ends, or stays at $180 at most while
; the player holds the arrow. wall_right: the same on his right, 3 pixels from the middle of the tile on his left.
; Out:     p_x, rx, p_sx = 0, TOUCH_LEFT or TOUCH_RIGHT. p_xspeed, q_xs and k_xs, but none of them when he goes away from it, or holds the arrow
;          and is no faster than $180.
; Changes: A.
wall_left:
	lda #13 * PIXEL
	sta <rx
	lda <p_x
	and #OUTSIDE
	ora #13 * PIXEL
	sta <p_x
	stz <p_sx
	TOUCHES TOUCH_LEFT
	lda <p_xspeed
	bpl @done
	lda a:pad_held			; the button itself, also when he has no control
	and #PAD_LEFT
	beq stop_x
	lda <p_xspeed
	cmp #.loword(-U_180)
	bcs @done
	lda #.loword(-S_180)
	sta <q_xs
	lda #.loword(-U_180)
	sta <p_xspeed
	sta <k_xs
@done:	rts
wall_right:
	lda #3 * PIXEL
	sta <rx
	lda <p_x
	and #OUTSIDE
	ora #3 * PIXEL
	sta <p_x
	stz <p_sx
	TOUCHES TOUCH_RIGHT
	lda <p_xspeed
	bmi @done
	lda a:pad_held
	and #PAD_RIGHT
	beq stop_x
	lda <p_xspeed
	cmp #U_180 + 1
	bcc @done
	lda #S_180
	sta <q_xs
	lda #U_180
	sta <p_xspeed
	sta <k_xs
@done:	rts
stop_x:
	stz <q_xs
	stz <p_xspeed
	stz <k_xs
	rts

; head_16: he comes to 16 pixels below the upper blocks, exactly the next tile's middle. Then head: a ceiling ends his way up; when he was fast
; there are the sound and the effect of a bump.
; Out:     TOUCH_UP; his speed up is 0. head_16 also: p_y, ry.
; Changes: A, X.
head_16:
	lda #16 * PIXEL
	sta <ry
	stz <p_sy
	lda <p_y
	ora #INSIDE
	inc a
	sta <p_y
	bne head
	inc <p_y + 2
head:
	TOUCHES TOUCH_UP
	lda <p_yspeed
	bpl @done
	cmp #.loword(-U_200)
	bcs @quiet
	lda <p_flags
	and #PLAYER_HIDDEN
	bne @stop
.if STEPS = 60
	; The Machine Gun holds him under a ceiling: between two of its shots he falls 3 pixels and is lifted again. The original's shots come when he has touched the
	; ceiling again; ours come every 7 or 8 steps, sometimes just before that, and two lifts together would be a bump. So one as weak as that counts only
	; when he has been away from the ceiling longer than two shots.
	lda <p_yspeed
	cmp #.loword(-U_300)
	bcc @loud
	lda a:steps
	sec
	sbc f:head_at
	cmp #HEAD_AWAY
	bcc @quiet
@loud:
.endif
	jsr head_bump
@quiet:
.if STEPS = 60
	lda a:steps
	sta f:head_at
.endif
@stop:	stz <q_ys
	stz <p_yspeed
	stz <k_ys
@done:	rts

; feet_0: he comes to the edge of the blocks below. Then feet: he stands, with a sound when he fell faster than $400.
; Out:     TOUCH_FLOOR; his speed down is 0. feet_0 also: p_y, ry.
; Changes: A, X.
feet_0:
	stz <ry
	stz <p_sy
	lda <p_y
	and #OUTSIDE
	sta <p_y
feet:
	TOUCHES TOUCH_FLOOR
	lda <p_yspeed
	bmi @done
	cmp #U_400 + 1
	bcs @loud
@stop:	stz <q_ys
	stz <p_yspeed
	stz <k_ys
@done:	rts
@loud:
	lda #SOUND_LANDS
	jsr sound_keep
	bra @stop

; head_bump: the sound and two effects at his head. 0x417160. Changes A, X.
head_bump:
	lda #SOUND_HEAD
	jsr sound_keep
	phy
	jsr @one
	jsr @one
	ply
	rts
@one:	lda #EVENT_EFFECT
	ldy #EFFECT_BUMP
	jsr event_new
	bcs @none
	lda <p_x
	sta f:EVENTS + 4,x
	lda <p_x + 2
	sta f:EVENTS + 6,x
	lda <p_y
	sec
	sbc #8 * PIXEL
	sta f:EVENTS + 8,x
	lda <p_y + 2
	sbc #0
	sta f:EVENTS + 10,x
	lda #FX_LEFT
	sta f:EVENTS + 12,x
@none:	rts
; sound_keep: sound A, and Y stays. Changes A, X
sound_keep:
	phy
	jsr sound_new
	ply
	rts

; put_y: he comes to the height A, relative as ry: ry = A, and p_y with it; p_sy = 0. Of the slow way. Changes A.
put_y:
	pha
	sec
	sbc <ry
	bmi @up
	clc
	adc <p_y
	sta <p_y
	bcc @done
	inc <p_y + 2
	bra @done
@up:	clc
	adc <p_y
	sta <p_y
	bcs @done
	dec <p_y + 2
@done:	stz <p_sy
	pla
	sta <ry
	rts

.if SLOT_SHARE > 0
; share_of_way: A = SLOT_SHARE / 64 of how far he moves up or down in this step, 1/512 pixel. Keeps X, Y; changes bx.
share_of_way:
	lda <p_yspeed
	bpl :+
	eor #$FFFF
	inc a
:	sta <bx
	lda #0
	.repeat 6, B
	lsr <bx
	.if SLOT_SHARE & (32 >> B)
	clc
	adc <bx
	.endif
	.endrepeat
	rts
; block_at_0, block_at_1: A = what stops him in the tile of the left or the right column, A / 2 rows below the upper row of the four tiles
; (-2: the row above them): CLASS_BLOCK, 0 or another class. Above the rim of the map 0. Keeps Y; changes X, bx.
block_at_0:
	jsr tiles_at
	bra class_at
block_at_1:
	jsr tiles_at
	xba
class_at:
	and #$00FF
	tax
	lda f:player_class_of,x
	and #CLASS_WATER - 1
	rts
tiles_at:				; as look_around finds its rows
	sta <bx
	lda <at_y
	clc
	adc #RIM
	.repeat MID_SHIFT - 1
	lsr a
	.endrepeat			; 2 * (row + 2)
	clc
	adc <bx
	bmi @none
	tax
	lda <at_x
	clc
	adc #RIM
	.repeat MID_SHIFT
	lsr a
	.endrepeat			; column + 2
	clc
	adc f:ROW_START,x
	tax
	lda f:WALL_MAP - 2,x
	rts
@none:	lda #0
	rts
.endif

; ---------------------------------------------------------------- the walls

; step_player_walls: the walls around Quote put him back, stop him or carry him, and he learns what he touches. Behind the objects' step, because
; they may have moved him. The tiles are looked at only when he comes to other ones or somebody has changed one.
; In:      D = 0; p_touch = 0; his place and speeds; boxes_void = not 0 when a tile has changed.
; Out:     D = 0; p_touch; his place and speeds, corrected; p_wet.
; Changes: A, X, Y, rx, ry, bx, by, sounds and effects.
step_player_walls:
	lda #PLAYER_PAGE
	tcd
	lda <p_x + 1
	and #.loword(-MID_TILE)
	cmp <at_x
	bne other_place
	lda <p_y + 1
	and #.loword(-MID_TILE)
	cmp <at_y
	bne other_place
	lda boxes_void			; a tile has changed
	bne other_place
known:
	; the four tiles are the same as in the step before, so the way for them is, too. 0 = nothing around him
	ldx <at_way
	beq walls_done
	jmp (.loword(ways),x)
other_place:
	jsr look_around
	bra known

way_none:
walls_done:
	lda water_moves			; the room has a level of water
	bne @level
	lda #0
	tcd
	rts
@level:	; in it from 4 pixels below its surface on
	lda water_y
	clc
	adc #4 * PIXEL
	tax
	lda water_y + 2
	adc #0
	cmp <p_y + 2
	bmi @in
	bne @out
	cpx <p_y
	bcs @out
@in:	TOUCHES TOUCH_WATER
@out:	lda #0
	tcd
	rts

.macro PLACE_IN_TILE
	lda <p_x
	and #INSIDE
	sta <rx
	lda <p_y
	and #INSIDE
	sta <ry
.endmacro

; Plain blocks: a way for each of the 15 cases, 1 upper left, 2 upper right, 4 lower left, 8 lower right
.repeat 15, M
.if M + 1 <> 12
.ident(.sprintf("way_%d", M + 1)):
	PLACE_IN_TILE
	.if (M + 1) & 1
	BLOCK 0, 0, 0, ((M + 1) & 4) = 0
	.endif
	.if (M + 1) & 2
	BLOCK 1, 0, 0, ((M + 1) & 8) = 0
	.endif
	.if (M + 1) & 4
	BLOCK 0, 1, 0, ((M + 1) & 1) = 0
	.endif
	.if (M + 1) & 8
	BLOCK 1, 1, 0, ((M + 1) & 2) = 0
	.endif
	jmp walls_done
.endif
.endrepeat

; A floor. Down to 4 pixels into it he just stands
.macro FLOOR in_the_air, done
	.local deep, loud, stands, inside
	lda <p_y
	and #INSIDE
	bne inside
	jmp in_the_air			; above it: the feet touch nothing at 0
inside:
	cmp #4 * PIXEL + 1
	bcs deep
	lda <p_y
	and #OUTSIDE
	sta <p_y
	stz <p_sy
	lda #TOUCH_FLOOR
	tsb <p_touch
	lda <p_yspeed
	bmi stands
	cmp #U_400 + 1
	bcs loud
	stz <q_ys
	stz <p_yspeed
	stz <k_ys
stands:	jmp done
loud:	jsr feet
	jmp done
deep:	PLACE_IN_TILE
	BLOCK 0, 1, 0, 0		; he stands in front of the opening, on its floor's height: nothing to pass
	BLOCK 1, 1, 0, 0
.endmacro
way_12:
	FLOOR way_12_done, way_12_done
way_12_done:
	jmp walls_done

way_under_floor:			; and water above: down to 5 pixels below its lower edge, so everywhere he can stand
	lda <p_y
	and #INSIDE
	cmp #13 * PIXEL
	bcs :+
	TOUCHES TOUCH_WATER
:	FLOOR under_floor_done, under_floor_done
under_floor_done:
	jmp walls_done

way_surface:				; water below: from its middle, less 8 pixels, on
	lda <p_y
	and #INSIDE
	cmp #8 * PIXEL + 1
	bcs way_under
	jmp walls_done
way_under:
	TOUCHES TOUCH_WATER
	jmp walls_done

; The slow way: one test after another, at_test names them. Y = place in it
.macro NEXT_TEST
	iny
	iny
	ldx a:at_test,y
	jmp (.loword(tests),x)
.endmacro
way_mixed:
	lda <p_x
	and #INSIDE
	sta <rx
	lda <p_y
	and #INSIDE
	clc
	adc #BIAS * PIXEL
	sta <ry
	stz <p_wet
	ldy #0
	ldx <at_test
	jmp (.loword(tests),x)

.repeat 4, T
.ident(.sprintf("test_%d_%d", CLASS_BLOCK, T)):
	BLOCK T & 1, T >> 1, BIAS, 1
	NEXT_TEST
.repeat 8, K
.ident(.sprintf("test_%d_%d", CLASS_SLOPES + K, T)):
	SLOPE K, T & 1, T >> 1
	NEXT_TEST
.endrepeat
.ident(.sprintf("test_%d_%d", CLASS_WET_SPIKES, T)):
	NEAR_TILE T & 1, T >> 1, 8, -7, 7, .ident(.sprintf("no_wet_%d", T))
	sta <p_wet			; not 0
	TOUCHES TOUCH_SPIKES | TOUCH_WATER
.ident(.sprintf("no_wet_%d", T)):
	NEXT_TEST
.ident(.sprintf("test_%d_%d", CLASS_SPIKES, T)):
	NEAR_TILE T & 1, T >> 1, 8, -7, 7, .ident(.sprintf("no_spike_%d", T))
	TOUCHES TOUCH_SPIKES
.ident(.sprintf("no_spike_%d", T)):
	NEXT_TEST
.repeat 4, D
.ident(.sprintf("test_%d_%d", CLASS_CURRENTS + D, T)):
	NEAR_TILE T & 1, T >> 1, 11, -14, 14, .ident(.sprintf("no_current_%d_%d", D, T))
	TOUCHES TOUCH_CURRENT << D
.ident(.sprintf("no_current_%d_%d", D, T)):
	NEXT_TEST
.endrepeat
.ident(.sprintf("test_%d_%d", CLASS_WATER, T)):
	NEAR_TILE T & 1, T >> 1, 10, -8, 13, .ident(.sprintf("no_water_%d", T))
	TOUCHES TOUCH_WATER
.ident(.sprintf("no_water_%d", T)):
	NEXT_TEST
.endrepeat
test_end:
	; behind the last test of the list
	jmp walls_done

; look_around: which tiles are around him now, and how they are tested.
; In:      p_x, p_y, the map.
; Out:     at_x, at_y = where that is; at_way = the way for these tiles, 0 = there is nothing; at_test = the list of the slow way.
; Changes: A, X, Y, rx, ry, bx, by.
look_around:
	lda <p_x + 1
	and #.loword(-MID_TILE)
	sta <at_x
	clc
	adc #RIM
	.repeat MID_SHIFT
	lsr a
	.endrepeat
	sta <rx				; column + 2
	lda <p_y + 1
	and #.loword(-MID_TILE)
	sta <at_y
	clc
	adc #RIM
	.repeat MID_SHIFT - 1
	lsr a
	.endrepeat
	tax				; 2 * (row + 2)
	; Below and right of the map is nothing; above and left the rim is read, and further away the numbers are large
	stz <at_way
	lda map_height
	inc a
	inc a
	asl a
	sta <ry
	cpx <ry
	bcs around_nothing
	lda map_width
	inc a
	cmp <rx
	bcs :+
around_nothing:
	rts
:	lda f:ROW_START,x
	clc
	adc <rx
	tax
	lda f:WALL_MAP - 2,x
	sta <bx				; the upper two
	txa
	clc
	adc map_pitch
	tax
	lda f:WALL_MAP - 2,x
	sta <by
	ora <bx
	beq around_nothing
	; Their classes
.macro CLASS_OF from, upper, to
	.local none
	lda from
	.if upper
	xba
	.endif
	and #$00FF
	beq none
	tax
	lda f:player_class_of,x
	and #$00FF
none:	sta to
.endmacro
	CLASS_OF bx, 0, at_test
	CLASS_OF bx, 1, at_test + 2
	CLASS_OF by, 0, at_test + 4
	CLASS_OF by, 1, at_test + 6
	ora <at_test
	ora <at_test + 2
	ora <at_test + 4
	beq around_nothing
	cmp #CLASS_BLOCK + 1
	bcs around_special
	; Only blocks: a bit for each of the four is the number of the way
	lda <at_test + 6
	asl a
	ora <at_test + 4
	asl a
	ora <at_test + 2
	asl a
	ora <at_test
	asl a
	sta <at_way
	rts
around_special:
	; The same left and right?
	lda <at_test
	cmp <at_test + 2
	bne around_mixed
	lda <at_test + 4
	cmp <at_test + 6
	bne around_mixed
	lda <at_test
	beq around_below
	cmp #CLASS_WATER
	bne around_mixed
	lda <at_test + 4
	cmp #CLASS_WATER
	bne :+
	lda #WAY_UNDER
	sta <at_way
	rts
:	cmp #CLASS_BLOCK
	bne around_mixed
	lda #WAY_UNDER_FLOOR
	sta <at_way
	rts
around_below:
	lda <at_test + 4
	cmp #CLASS_WATER
	bne around_mixed
	lda #WAY_SURFACE
	sta <at_way
	rts
around_mixed:
	; A list of the tests, up to 8 and the end. The classes are read before the list grows over them
	lda <at_test + 6
	pha
	lda <at_test + 4
	pha
	lda <at_test + 2
	pha
	lda <at_test
	pha
	ldy #0
	ldx #0				; 2 * number of the tile
around_tile:
	pla
	sta <bx
	and #CLASS_WATER - 1
	beq :+
	jsr around_add
:	lda <bx
	and #CLASS_WATER
	beq :+
	jsr around_add
:	inx
	inx
	cpx #8
	bcc around_tile
	lda #0
	sta a:at_test,y
	lda #WAY_MIXED
	sta <at_way
	rts
around_add:	; test A of tile X: at 8 * A + X in the table
	asl a
	asl a
	asl a
	stx <by
	ora <by
	sta a:at_test,y
	iny
	iny
	rts

ways:	.addr .loword(way_none)
.repeat 15, M
	.addr .loword(.ident(.sprintf("way_%d", M + 1)))
.endrepeat
	.addr .loword(way_under), .loword(way_under_floor), .loword(way_surface), .loword(way_mixed)

tests:	; 4 for each class; class 0 is the end of the list
	.addr .loword(test_end), 0, 0, 0
.repeat TESTS - 1, C
.repeat 4, T
	.addr .loword(.ident(.sprintf("test_%d_%d", C + 1, T)))
.endrepeat
.endrepeat

.segment "ENGINE_DATA"
; The class of each attribute, as the player sees it. 3, 4, $44, $61's likes: he and the objects differ
player_class_of:
.repeat 256, N
	.if N = 5 || N = $41 || N = $43 || N = $46
	.byte CLASS_BLOCK
	.elseif N = $61
	.byte CLASS_BLOCK | CLASS_WATER
	.elseif N = 2 || N = $60
	.byte CLASS_WATER
	.elseif N = $42
	.byte CLASS_SPIKES
	.elseif N = $62
	.byte CLASS_WET_SPIKES
	.elseif N >= $50 && N <= $57
	.byte CLASS_SLOPES + N - $50
	.elseif N >= $70 && N <= $77
	.byte (CLASS_SLOPES + N - $70) | CLASS_WATER
	.elseif N >= $80 && N <= $83
	.byte CLASS_CURRENTS + N - $80
	.elseif N >= $A0 && N <= $A3
	.byte (CLASS_CURRENTS + N - $A0) | CLASS_WATER
	.else
	.byte 0
	.endif
.endrepeat
