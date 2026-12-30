; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The pool of small things: 128 records of 16 bytes (64 in Oside: pool_clear) for smoke (type 4), the Undead Core's smoke (287), trails (265, 286), drops (73, 199),
; red energy (270) and clouds (295). draw.s has their drawing.
;	pool_new	a new one, from create_object when the game is built with POOLS
;	pool_burst	many clouds of smoke around a place at once. What a step has no time for waits, and pool_waiting makes it in the next ones
;	pool_step	all of them one step on: from engine_step, behind the objects and before the shots
;	pool_behind	... or, in a busy room, when the frame has been handed over: from ends_due (src/weapons/drops.s)
;	pool_settle	the clouds that were just made are pushed out of floors and walls: when Quote dies
;	pool_clear	none are left: from engine_start, and from the room's loader (src/room/room.s): nothing of the last room stays
;	pool_delete	all of one type are gone: when a script deletes a type
;	pool_unborn	smoke that a script makes while the game stands is not seen yet
;	seeds_on	the random numbers of what is not made are drawn all the same
; SA-1, A and X 16 bits. Who is called from outside wants DB = 0, and D = 0 unless its head says otherwise.
; Inside, a small thing is X, the distance of its record from POOL; the steps (step_* and what they call) have DB = the pool's bank and D = LISTS,
; only the swarm has its own (P_RED_IN); the makers (begin_*) DB = 0 and D = LISTS. A, X and Y are lost unless a line says otherwise.
.include "engine.inc"
.include "pool.inc"
.import pool_free		; the row of a place that is free (draw.s)
.export smoke_way : far		; for draw.s
; For draw.s, which has the drawing's names and not the engine's
.export pool_things : far, pool_begin : far, pool_end : far, pool_noise : far, pool_rows_fly : far, pool_rows_rest : far, pool_rows_up : far, pool_rows_less : far
pool_things	:= POOL
pool_noise	:= POOL_NOISE
pool_end	:= pool_top
pool_begin	:= pool_base
pool_rows_fly	:= pool_fly
pool_rows_rest	:= pool_rest
pool_rows_up	:= pool_up
pool_rows_less	:= pool_up_less

.ifdef FRAME_BUSY
.segment "BWREST2" : far
pool_left:	.res 2			; not 0: pool_step has left its walk to ends_due, with this c_most; above it how many clouds that wait come before it
pool_left_in:	.res 2			; pool_in of that moment: what the shots leave waiting has its turn in the next step
pool_late:	.res 2			; not 0: the walk comes behind the frame, until no small thing is left (pool_allows)
.endif
.segment "ENGINE"

P		= POOL
; Classes of tiles, as cells.s has them in class_of; CLASS_CURRENT, in engine.inc: wind without water, nothing for a small thing
CLASS_BLOCK	= 2
CLASS_WATER	= 6
CLASS_BLOCK_WATER = 8
CLASS_SLOPE	= 10			; $50 to $57, then the same in water: ceilings, then ground
CLASS_SLOPE_WATER = 26
CLASS_CURRENT_WATER = 50
HALF_TILE	= 16			; in half pixels
TILE_HALVES	= 5			; a tile is 2 ^ 5 half pixels
TILE_IN		= (1 << TILE_HALVES) - 1	; where in its tile a place is
CLOUD_BOX	= 2 * 4			; smoke reaches 4 pixels to each side, as in the original's table of types (4 and 287)
CLOUD_ASKS	= 2 * TIME(10)		; it asks the walls at least so often, 2 for each frame
CLOUD_MOST	= 6			; so many ask in one frame, about 700 cycles each
CLOUD_FEW	= 3			; ... in one that is late already, or behind one that was nearly full (CLOUD_BUSY, in 16 cycles). Who has not asked asks in the next one
CLOUD_BUSY	= 120000 / 16
CLOUD_LEAST	= 1			; ... and in one behind an even fuller one
POOL_BUSY	= 80000 / 16		; from a frame on that took so long the walk comes when the frame has been handed over (pool_behind)
CLOUD_BUSIEST	= 135000 / 16
CLOUD_NEAR	= 2			; ... and in the next frame when a block is so near that it may touch it
CLOUD_SLOWER	= 2 * TIME(14)		; so old it has half of its speed

SMOKE_PICTURE	= TIME(4)
UD_PICTURE	= TIME(1)
TRAIL_PICTURE	= TIME(3)
FAN_PICTURE	= TIME(6)
DROP_GRAVITY	= ACCEL($20)
DROP_FASTEST	= SPEED($5FF)
DROP_FREE	= TIME(10)		; so long a drop asks no wall: it has to leave the water that splashed it
RED_GRAVITY	= ACCEL($40)
RED_FASTEST	= SPEED($5FF)
RED_LIFE	= TIME(50)
RED_PULL	= ACCEL($200)
RED_START	= SPEED($200)
RED_LIMIT	= SPEED($80)
RED_LIMIT_MOST	= SPEED($100)
POOL_BLOCK	= .loword(POOL) / $2000	; of the window
CLOUD_LEFT	= LIFT_HALVES - 2 * 64	; half pixels: beyond these it is gone
CLOUD_TOP	= LIFT_HALVES - 2 * 32

UNSEEN		= $8000			; of the upper word of a place: 16,384 pixels below, where no camera comes

c_x		= t_1			; the walls of smoke: where the cloud is, with half a tile more, so that its upper bits are its tile's
c_y		= t_2
c_next		= t_3			; 2 * the frames until it has to ask again
c_edge		= t_4			; the side that is looked at
c_line		= t_6
c_most		= w_masks		; so many more may ask in this frame
p_add		= t_5			; what a frame adds to P_TIMER and P_MORE: $0201 when it counts, else $0200
p_keep		= t_7
p_at		= t_8			; the record, while X is needed otherwise
Q		= .loword(POOL)		; in the step and the drawing DB is the pool's bank: a:Q + P_X,x. X = a distance from POOL, up to pool_stop: in most
				; rooms the records lie in the next bank, and an index reaches over its border

; On to the next one: the same few orders behind each kind of thing. C is known: "clear" or "set"
.macro P_NEXT carry
	txa
	.if .xmatch({carry}, set)
	adc #POOL_RECORD - 1
	.else
	.ifblank carry
	clc
	.endif
	adc #POOL_RECORD
	.endif
	tax
	cpx <pool_top
	bcs :+
	lda a:Q + P_KIND,x
	and #$00FF
	txy
	tax
	jmp (pool_steps,x)
:	jmp pool_last
.endmacro

; Goes to `where` in a frame that does not count. Else C = 1 at 60 steps
.macro P_TICK where
	.local @counts
	.if STEPS <> 50
	lda <p_add
	lsr a
	bcs @counts
	jmp where
@counts:
	.endif
.endmacro

; pos += speed, 24 bits. 10 to 34 cycles
.macro P_MOVE pos, speed
	.local @back, @done
	lda a:Q + speed,x
	beq @done
	bmi @back
	clc
	adc a:Q + pos,x
	sta a:Q + pos,x
	bcc @done
	inc a:Q + pos + 2,x
	bra @done
@back:	clc
	adc a:Q + pos,x
	sta a:Q + pos,x
	bcs @done
	dec a:Q + pos + 2,x
@done:
.endmacro

; The next picture every period + 1 counted frames; behind the last one, row `end` of the block `rows`, it is gone. Ends the thing's step.
.macro P_ANIMATE period, rows, end
	.local @picture, @on
	P_TICK pool_next
	.if period > 0
	lda a:Q + P_TIMER,x
	inc a				; the byte above it stays
	.endif
	.if period > 0
	sta a:Q + P_TIMER,x
	and #$00FF
	cmp #(period) + 1
	bcs @picture
	P_NEXT clear
@picture:
	lda a:Q + P_TIMER,x
	and #$FF00
	sta a:Q + P_TIMER,x
	.endif
	lda a:Q + P_PIC,x
	clc
	adc #ROW
	sta a:Q + P_PIC,x
	sbc <rows			; 1 less: C = 0
	cmp #(end) * ROW - 1
	bcc @on
	jmp pool_gone
@on:
	.if period > 0
	jmp pool_next			; seldom: no copy of the way on
	.else
	P_NEXT clear
	.endif
.endmacro

; The frames count, and on to the next one. To `picture` when its next picture is due, at age `most`; to `none` behind the last one. C = 0 before it. Out: A = the kind of the next one
.macro P_AGES most, picture, none
	.if STEPS = 50
	adc #$0201
	.else
	adc <p_add
	.endif
	sta a:Q + P_TIMER,x
	and #$00FF
	cmp #most
	bcs picture
	txa
	adc #POOL_RECORD
	tax
	cpx <pool_top
	bcs none
	lda a:Q + P_KIND,x
	and #$00FF
.endmacro

; The step of smoke that flies, of the kind `own`: P_ANIMATE, but the frames since it began to fly are counted, too (P_MORE), and it asks for walls at the age that it has worked out
; (cloud_next): the upper byte of P_KIND against that of P_TIMER. Most of it stands in a row: while the next one is of the same kind it goes on without the table of the kinds.
; In a full frame few may ask, and once these are through, nobody else looks whether he had to (@tired): 60 cycles for one that keeps its picture, else 90. rare: without that
.macro P_FLIES own, period, rows, end, rare
	.local @again, @goes, @walls, @goes_on, @tired, @other, @picture, @on, @last
	tyx
	.align 2, $EA			; a jump to an odd address costs a cycle more
@again:	lda a:Q + P_TIMER,x
	ora #$00FF
	cmp a:Q + P_KIND,x
	bcs @walls
@goes:	lda a:Q + P_TIMER,x
	P_AGES (period) + 1, @picture, @last
	cmp #own
	beq @again
@other:	txy
	tax
	jmp (pool_steps,x)
@last:	jmp pool_last
@walls:	dec <c_most
	.ifblank rare
	bmi @tired			; so many have asked in this frame: in the next one. Nor may anybody else
	.else
	bmi @goes_on
	.endif
	jsr pool_walls
@goes_on:
	clc
	bra @goes
	.ifblank rare
@tired:	clc
	lda a:Q + P_TIMER,x
	P_AGES (period) + 1, @picture, @last
	cmp #own
	beq @tired
	bra @other
	.endif
@picture:
	lda a:Q + P_TIMER,x
	and #$FF00
	sta a:Q + P_TIMER,x
	lda a:Q + P_PIC,x
	clc
	adc #ROW
	sta a:Q + P_PIC,x
	sbc <rows			; 1 less: C = 0
	cmp #(end) * ROW - 1
	bcc @on
	jmp pool_gone
@on:	jmp pool_next
.endmacro

; From a "new" kind to the kind itself. The byte above it stays
.macro P_OLD
	inc a:Q + P_KIND,x
	inc a:Q + P_KIND,x
.endmacro

; ---- All of them, one step

; New smoke may have been made in a wall
.macro P_NEW_WALLS
	.local @later, @done
	dec <c_most
	bmi @later
	jsr pool_push
	bra @done
@later:	lda a:Q + P_KIND,x
	and #$00FF
	sta a:Q + P_KIND,x
@done:
.endmacro

; pool_step: all small things one step on. DB = 0, D = 0. Changes A, X, Y, t_*, h_1, w_1, w_2, w_masks to w_reached_y, new_*.
; In a busy room (POOL_BUSY) the clouds that wait and the walk, the dearest part, come when the frame has been handed over (pool_behind, from ends_due): the picture shows the small things as
; the last step left them, 1/60 second old, and before the next step they are where they always were. The random numbers do not hang on it: what finds no place draws them all the same
; (pool_full), and what waits has numbers of its own. It stays so until no small thing is left: with every change to and fro all of them would stand still for one frame, or go two steps in
; one, and that a full room would do in every tenth frame. How many clouds come and how many ask the walls is decided here in both cases, by the time that is used here.
pool_step:
	jsl pool_allows
	.ifdef FRAME_BUSY
	bne @clouds_ask
	.endif
	jsr pool_waiting		; with what the objects made in this frame, no more than one step's
	stz pool_made
	lda pool_top
	bne @clouds_ask
	rts
@clouds_ask:
	ldx #CLOUD_MOST
	.ifdef FRAME_CLOCK
	lda a:FRAME_CLOCK		; as in pool_burst: 57 % of the frame are used
	bne @few
	.ifdef FRAME_BUSY
	lda a:FRAME_BUSY		; or the last frame was nearly full
	cmp #CLOUD_BUSY
	bcc @most_known
	cmp #CLOUD_BUSIEST
	bcc @few
	ldx #CLOUD_LEAST
	bra @most_known
	.else
	bra @most_known
	.endif
@few:	ldx #CLOUD_FEW
@most_known:
	.endif
	.ifdef FRAME_BUSY
	lda f:pool_late
	beq pool_walk
	lda pool_in
	sta f:pool_left_in
	lda pool_allow
	sec
	sbc pool_made
	bcs :+
	lda #0
:	stz pool_made
	xba
	stx t_1
	ora t_1
	sta f:pool_left			; the shots' smoke is made between here and there: K_FRESH, whose turn comes in the next step
nothing_left:
	rts
; pool_behind: what pool_step has left. DB = 0, D = 0. Changes A, X, Y, t_*, h_1, w_1, w_2, w_masks to w_reached_y, new_*
pool_behind:
	lda f:pool_left
	beq nothing_left
	pha
	lda #0
	sta f:pool_left			; what is made from here on has its first step in this walk
	lda pool_allow
	pha
	lda pool_made
	pha
	lda pool_in
	pha
	lda f:pool_left_in
	sta pool_in
	stz pool_made
	lda 8,s
	and #$00FF
	sta pool_allow
	jsr pool_waiting
	pla
	sta pool_in
	pla
	sta pool_made
	pla
	sta pool_allow
	pla
	and #$00FF
	tax
	lda pool_top
	beq nothing_left
pool_walk:
	.endif
	stx c_most
	phb
	phd
	pea .loword(^POOL * $0101)
	plb
	plb
	lda #LISTS
	tcd
	.if STEPS <> 50
	lda f:step50
	beq :+
	lda #1
:	ora #$0200
	sta <p_add
	.endif
	ldx <pool_base
	lda a:Q + P_KIND,x
	and #$00FF
	txy
	tax
	jmp (pool_steps,x)
; pool_gone: the one at X ends; pool_next: on to the next one. Both are jumped to at the end of a thing's step
pool_gone:
	lda a:Q + P_KIND,x
	and #$FF00
	sta a:Q + P_KIND,x
	lda #.loword(pool_free)
	sta a:Q + P_PIC,x
	cpx <pool_seek
	bcs pool_next
	stx <pool_seek
pool_next:
	P_NEXT
	; The highest ones may have ended: the walk gets shorter
pool_last:
	ldx <pool_top
@last:	lda a:Q - POOL_RECORD + P_KIND,x
	and #$00FF
	bne @done
	txa
	sec
	sbc #POOL_RECORD
	tax
	cmp <pool_base
	bne @last
	ldx #0				; there is none
@done:	stx <pool_top
	pld
	plb
	rts

; The step of each kind, by K_*. In: Y = the record, X = its kind. Each ends with P_NEXT, pool_next or pool_gone
pool_steps:
	.addr step_free, step_smoke_new, step_smoke, step_smoke_up_new, step_smoke_up, step_ud_new, step_ud, step_trail, step_spin, step_fan
	.addr step_cloud_new, step_cloud, step_drop, step_drop, step_red_fall, step_red_rise, step_smoke_unseen, step_fresh
	.addr step_free, step_fresh, step_red_swarm_new, step_red_swarm

	; Made by a shot between pool_step and pool_behind: from the next step on it is new
step_fresh:
	tyx
	lda a:Q + P_KIND,x
	and #.loword(~K_FRESH)
	sta a:Q + P_KIND,x
step_free:
	tyx
	P_NEXT

; Smoke does not move in its step: the drawing works out where its first speed has brought it after so many frames (smoke_way).
; So its step only counts its age and its pictures, and asks the walls
step_smoke:
	P_FLIES K_SMOKE, SMOKE_PICTURE, pool_fly, ROW_SMOKE + 8
; The first step of a cloud: its kind is the one that flies from now on, and a wall that it was made in pushes it out, now or in the next step
; (P_NEW_WALLS). step_smoke_up_new and step_ud_new are the same for their kinds
step_smoke_new:
	tyx
	P_OLD
	P_NEW_WALLS
	P_ANIMATE SMOKE_PICTURE, pool_fly, ROW_SMOKE + 8
; Made while the game stood (pool_unborn): it comes to its place from far away, and this is its first step
step_smoke_unseen:
	tyx
	lda a:Q + P_Y + 1,x
	eor #UNSEEN
	sta a:Q + P_Y + 1,x
	lda a:Q + P_KIND,x
	eor #K_SMOKE_UNSEEN ^ K_SMOKE_NEW
	sta a:Q + P_KIND,x
	txy
	jmp step_smoke_new
; Smoke with the direction up, as a missile's burst: other rows of pictures (pool_up)
step_smoke_up:
	P_FLIES K_SMOKE_UP, SMOKE_PICTURE, pool_up, 8
step_smoke_up_new:
	tyx
	P_OLD
	P_NEW_WALLS
	P_ANIMATE SMOKE_PICTURE, pool_up, 8
; The Undead Core's smoke: other pictures, and they go on faster
step_ud:
	P_FLIES K_UD, UD_PICTURE, pool_fly, ROW_UD + 7, rare
step_ud_new:
	tyx
	P_OLD
	P_NEW_WALLS
	P_ANIMATE UD_PICTURE, pool_fly, ROW_UD + 7

; Trails (265, 286) stand still and only change their pictures, the second kind in each step that counts; a drop in a current (199) flies on as it
; was made, through all walls
step_trail:
	tyx
	P_ANIMATE TRAIL_PICTURE, pool_rest, ROW_TRAIL + 3
step_spin:
	tyx
	P_ANIMATE 0, pool_rest, ROW_SPIN + 3
step_fan:
	tyx
	P_MOVE P_X, P_XS
	P_MOVE P_Y, P_YS
	P_ANIMATE FAN_PICTURE, pool_rest, ROW_FAN + 5

; Clouds (295) fly on until they are far to the left of the room or above it
step_cloud_new:
	tyx
	P_OLD
	P_NEXT
step_cloud:
	tyx
	P_MOVE P_X, P_XS
	P_MOVE P_Y, P_YS
	lda a:Q + P_X + 1,x
	cmp #CLOUD_LEFT
	bcc @gone
	lda a:Q + P_Y + 1,x
	cmp #CLOUD_TOP
	bcc @gone
	P_NEXT set
@gone:	jmp pool_gone

; A drop falls. After its first ten steps a wall, the ground or water ends it; until then they push it as in the original, and a ceiling and slopes do at all times. The end of the
; room below ends it, too. Most drops are in an empty tile, a pixel or more from its edges: they are done with one look
DROP_BOX	= 2 * 1
drop_near:	ldy #DROP_BOX
	jsr drop_touch
	and #TOUCHES_LEFT | TOUCHES_RIGHT | TOUCHES_FLOOR | TOUCHES_WATER
	bne :+
	jmp drop_free
:	lda a:Q + P_TIMER,x
	and #$00FF
	cmp #DROP_FREE
	bcs drop_gone
	jmp drop_free
drop_gone:	jmp pool_gone
drop_outside:
	lda a:Q + P_Y + 1,x
	sec
	sbc #LIFT_HALVES
	bcc :+				; above the room
	.repeat TILE_HALVES
	lsr a
	.endrepeat
	cmp <map_height
	bcs drop_gone
:	jmp drop_free

step_drop:
	tyx
	jsr pool_tile
	bcs drop_outside
	bne drop_near
	lda a:Q + P_X + 1,x
	clc
	adc #HALF_TILE - DROP_BOX
	and #TILE_IN
	cmp #2 * HALF_TILE - 2 * DROP_BOX + 1
	bcs drop_near
	lda a:Q + P_Y + 1,x
	clc
	adc #HALF_TILE - DROP_BOX
	and #TILE_IN
	cmp #2 * HALF_TILE - 2 * DROP_BOX + 1
	bcs drop_near
	lda <water_moves
	bne drop_near
drop_free:	lda a:Q + P_TIMER,x
	and #$00FF
	cmp #DROP_FREE
	bcs :+
	P_TICK drop_falls
	inc a:Q + P_TIMER,x
:
drop_falls:	lda a:Q + P_YS,x
	clc
	adc #DROP_GRAVITY
	bmi :+
	cmp #DROP_FASTEST + 1
	bcc :+
	lda #DROP_FASTEST
:	sta a:Q + P_YS,x
	P_MOVE P_X, P_XS
	P_MOVE P_Y, P_YS
	P_NEXT

; drop_touch: the drop X, Y = its box in half pixels, against the map and the room's water: what stands in its way pushes it. Out: A = TOUCHES_*. Keeps X.
; Changes Y, t_*, w_masks to w_reached_y
drop_touch:
	stx <p_at
	sty <k_side
	sty <k_down
	lda a:Q + P_X + 1,x
	sta <c_x
	and #TILE_IN
	sta <c_edge
	lda a:Q + P_Y + 1,x
	sta <c_y
	and #TILE_IN
	sta <c_line
	jsr pool_touch
	lda <water_moves
	beq @no_water
	lda <c_y
	sec
	sbc #LIFT_HALVES + 2 * 4	; 4 pixels below the surface
	bcc @no_water
	cmp <water_y + 1
	bcc @no_water
	beq @no_water
	lda #TOUCHES_WATER
	tsb <k_touch
@no_water:
	jsr pool_pushed
	lda <k_touch
	rts

; Red energy that drips: it falls, or rises, for 50 steps or until it meets a wall
RED_BOX		= 2 * 4			; to the sides and above; none below its middle
step_red_fall:
	tyx
	lda a:Q + P_YS,x
	clc
	adc #RED_GRAVITY
	bmi red_goes
	cmp #RED_FASTEST + 1
	bcc red_goes
	lda #RED_FASTEST
	bra red_goes
step_red_rise:
	tyx
	lda a:Q + P_YS,x
	sec
	sbc #RED_GRAVITY
red_goes:
	sta a:Q + P_YS,x
	P_TICK @wall
	inc a:Q + P_TIMER,x
	lda a:Q + P_TIMER,x
	and #$00FF
	cmp #RED_LIFE + 1
	bcs @gone
@wall:	stx <p_at
	lda #RED_BOX
	sta <k_side
	stz <k_down
	lda a:Q + P_X + 1,x
	sta <c_x
	lda a:Q + P_Y + 1,x
	sta <c_y
	jsr pool_touch
	ldx <p_at
	lda <k_touch
	and #$00FF			; water does nothing to it
	bne @gone
	P_MOVE P_X, P_XS
	P_MOVE P_Y, P_YS
	P_NEXT
@gone:	jmp pool_gone

; Red energy that swarms around its parent, through all walls: pulled towards it, with a highest speed of its own. All that stand in a row are one loop,
; about half of what each of them takes alone. In it D is the record in the window, so that X and Y are free: they hold where the parent is, in half
; pixels as the places are from their second byte on; and DB = 0.
; The loop's end: another kind, as the empty record behind the large pool has, or the sign of D behind the small one.
POOL_WINDOW	= WINDOW + (POOL & $1FFF)
LARGE_BLOCK	= (POOL_LARGE & $1FFFF) / $2000
LARGE		= POOL_LARGE - POOL	; the large pool's place, as a distance from the small one
.assert POOL_WINDOW + POOL_FEW * POOL_RECORD = $8000 && (POOL_WINDOW & $FF) = 0 && (POOL_LARGE & $FF) = 0, error, "The swarm's loop knows its end by the sign of D"
.assert LARGE < $10000 - POOL_SIZE - POOL_RECORD && (LARGE & (2 * POOL_RECORD - 1)) = 0 && (POOL_LARGE & $1FFF) + POOL_SIZE + POOL_RECORD <= $2000, error, "The large pool"
red_who		= t_4			; the parent that X and Y are for: the number of its record * 256
red_pull	= t_6			; 1 less than the pull
red_across	= t_7			; the highest speed across: twice the limit
red_down	= t_8			; and three times down
red_low_x	= t_3			; the lowest bytes of the parent's place, in the upper halves
red_low_y	= t_5

; One axis: speed += pull towards the parent, no faster than `most`; place += speed. `register` is where the parent is.
; first: the speed may still be beyond both limits, as it was made; behind the first pull only the side that it is pulled to counts.
; 47 cycles, 13 more when it flies to lower places
.macro P_PULL pos, speed, register, from, most, first
	.local @to_right, @other_left, @exactly, @same, @to_left, @slower, @fastest, @back, @back_fastest, @still, @goes, @left_slower, @done
	register <pos + 1
	beq @same
	bcc @to_left
@to_right:
	lda <speed			; to higher ones. C = 1: 1 more
	adc red_pull
	bmi @slower			; C = 0
	cmp most
	bcs @fastest
@goes:	sta <speed
	adc <pos
	sta <pos
	bcc @done
	inc <pos + 2
	bra @done
@same:	lda <pos - 1			; to 1/512 pixel, as the original compares them. The lowest byte of a place lies in the upper half here
	and #$FF00
	cmp from
	beq @exactly
	bcs @other_left
	sec
	bra @to_right
@other_left:
	clc
	bra @to_left
@exactly:
	.ifnblank first
	jsr red_stays_new
	.endif
	clc
	lda <speed
	bpl @goes
	bra @back
@left_slower:
	.ifnblank first
	cmp most
	bcs @fastest
	.else
	clc
	.endif
	bra @goes
@fastest:
	lda most
	clc
	bra @goes
@slower:
	.ifnblank first
	eor #$FFFF
	bra @still
	.else
	bra @back
	.endif
@to_left:
	lda <speed			; to lower ones. C = 0: 1 more
	sbc red_pull
	bpl @left_slower
	eor #$FFFF			; 1 less than its amount
@still:	cmp most
	bcs @back_fastest
	eor #$FFFF
@back:	sta <speed			; C = 0
	adc <pos
	sta <pos
	bcs @done
	dec <pos + 2
	bra @done
@back_fastest:
	lda most
	eor #$FFFF
	inc a
	clc
	bra @back
@done:
.endmacro

; Into the loop's names: the window, DB = 0, D = the record Y
.macro P_RED_IN
	lda <pool_base			; both blocks as constants: src/join/fxpak_places.py wants to know them
	beq :+
	lda #LARGE_BLOCK
	bra :++
:	lda #POOL_BLOCK
:	sta f:BMAP			; its upper byte is a register that only the main CPU can write
	pea 0
	plb
	plb
	tya
	clc
	adc a:pool_window		; DB = 0 by now
	tcd
.endmacro
; The limits and the pull of the one at D: A = its limit
.macro P_RED_LIMITS
	sta red_down
	asl a
	sta red_across
	adc red_down			; C = 0
	sta red_down
	lda <P_TIMER
	and #$00FF
	sta red_pull
.endmacro

; Another parent than the one before. A = its number and the limit, eor red_who
red_other:
	jsr red_parent
	bcc red_known
	jmp red_gone
step_red_swarm:
	P_RED_IN
	stz red_who			; nobody has the number 0
red_one:
	lda <P_MORE			; its limit, and above it the number of its parent
	eor red_who
	cmp #$0100
	bcs red_other
red_known:
	P_RED_LIMITS
	P_PULL P_X, P_XS, cpx, red_low_x, red_across
	P_PULL P_Y, P_YS, cpy, red_low_y, red_down
	lda <POOL_RECORD + P_KIND - 1	; the next one's kind, in the upper byte
	cmp #K_RED_SWARM << 8
	bcc red_leaves
	tdc
	adc #POOL_RECORD - 1		; C = 1
	tcd
	bmi red_leaves
	jmp red_one
	; Behind the last place, or another kind
red_leaves:
	tdc
	sec
	sbc a:pool_window		; DB = 0
	tax
	jsr red_out
	P_NEXT

red_gone:				; it is gone, and so is the energy
	tdc
	sec
	sbc a:pool_window		; DB = 0
	tax
	jsr red_out
	jmp pool_gone

; The first step of each, and of those that had not been pulled across and down yet: in an unlucky moment they are exactly beside their parent
step_red_swarm_new:
	P_RED_IN
	stz red_who
	lda <P_MORE
	jsr red_parent
	bcc :+
	jmp red_gone
:	P_RED_LIMITS
	inc <P_KIND			; the byte above it stays
	inc <P_KIND
	P_PULL P_X, P_XS, cpx, red_low_x, red_across, 1
	P_PULL P_Y, P_YS, cpy, red_low_y, red_down, 1
	jmp red_leaves
; Across or down it is exactly where its parent is, so it was not pulled that way: it stays new until it has been. D = its record. Changes A
red_stays_new:
	lda <P_KIND
	and #$FF00
	ora #K_RED_SWARM_NEW
	sta <P_KIND
	rts

; red_parent: X, Y = where the parent is, and red_who. A = its number and the limit, eor red_who. Out: A = the limit; C = 1: it is gone
red_parent:
	eor red_who
	pha
	and #$FF00
	sta red_who
	lsr a				; its handle
	tax
	pla
	and #$00FF
	pha
	lda f:RECORDS + r_type,x
	beq @gone
	bmi @gone
	lda f:RECORDS + r_x - 1,x	; the lowest bytes, in the upper halves
	and #$FF00
	sta red_low_x
	lda f:RECORDS + r_y - 1,x
	and #$FF00
	sta red_low_y
	lda f:RECORDS + r_y + 1,x
	clc
	adc #LIFT_HALVES
	tay
	lda f:RECORDS + r_x + 1,x
	clc
	adc #LIFT_HALVES
	tax
	pla
	clc
	rts
@gone:	pla
	sec
	rts
; red_out: D and DB as the other kinds have them. Keeps X. Changes A
red_out:
	pea .loword(^POOL * $0101)
	plb
	plb
	lda #LISTS
	tcd
	rts

; pool_tile: what is at the middle of the thing at X. Out: A = the class of its tile (0 = nothing) with Z, and C = 0; C = 1: it is outside
; of the room. DB = the pool's bank, D = LISTS. Keeps X, Y. Changes A, t_7, t_8.
pool_tile:
	stx <p_at
	lda a:Q + P_X + 1,x
	clc
	adc #.loword(HALF_TILE - LIFT_HALVES)
	.repeat TILE_HALVES
	lsr a
	.endrepeat
	cmp <map_width
	bcs pool_off
	sta <p_keep
	lda a:Q + P_Y + 1,x
	clc
	adc #.loword(HALF_TILE - LIFT_HALVES)
	.repeat TILE_HALVES
	lsr a
	.endrepeat
	cmp <map_height
	bcs pool_off
	asl a
	tax
	lda f:ROW_START + 4,x
	clc
	adc <p_keep
	tax
	lda f:WALL_MAP,x
	and #$00FF
	tax
	lda f:class_of,x
	ldx <p_at
	clc
	and #$00FF
pool_off:	rts

; ---- Things and walls, as objects against the map in the original (0x471160): the four tiles around the thing, one after the other. A block pushes it back when a side is
; less than half a tile deep in it (0x4705C0), slopes by the line under or above its middle (0x470870 to 0x470FA0), and what the first tile pushed counts for the next.
; k_side = its box from the middle to the sides and up, k_down = down, c_x and c_y = where it is, all in half pixels. Out: k_touch = TOUCHES_*, k_stop = what becomes of its speed up or down,
; c_x and c_y after the pushes, k_near: not 0 = a block or a slope is so near that the next step may touch it. DB = the pool's bank, D = LISTS. Changes A, X, Y, t_7, w_*
TOUCHES_LEFT	= $01			; as in the original
TOUCHES_CEILING	= $02
TOUCHES_RIGHT	= $04
TOUCHES_FLOOR	= $08
TOUCHES_WATER	= $100
STOPS		= 1			; k_stop
STOPS_UP	= 2			; ... only when it goes up
STOPS_DOWN	= 4
EDGE		= 2 * 5			; so far from the middle of a block its other sides count
names .set w_masks + 2			; behind c_most: cells.s has these 15 words for objects, whose step is over by now
.macro K_WORD name
	name = names
	names .set names + 2
.endmacro
K_WORD k_touch
K_WORD k_stop
K_WORD k_near
K_WORD k_side
k_up		= k_side		; the same for all
K_WORD k_down
K_WORD k_u				; where it is from the middle of the first tile
K_WORD k_v
K_WORD k_cu				; ... of the tile that is tested
K_WORD k_cv
K_WORD k_du
K_WORD k_dv
K_WORD k_index
K_WORD k_top				; its upper side
K_WORD k_line				; the slope's line
.assert names <= w_reached_y + 6 && w_reached_y + 6 - LISTS <= 256, error, "What pool_touch uses has to lie in the page of LISTS"
.macro TOUCH_TILE du, dv
	.local skip
	.if du
	lda <k_u			; does the box reach into the tile?
	clc
	adc <k_side
	cmp #HALF_TILE + 1
	.else
	lda <k_side
	clc
	adc #HALF_TILE - 1
	cmp <k_u
	.endif
	bcc skip
	.if dv
	lda <k_v
	clc
	adc <k_down
	cmp #HALF_TILE + 1
	.else
	lda <k_up
	clc
	adc #HALF_TILE - 1
	cmp <k_v
	.endif
	bcc skip
	ldx <k_index
	lda f:WALL_MAP - 2 + du,x
	and #$00FF
	beq skip
	tax
	lda f:class_of,x
	and #$00FF
	beq skip
	ldx #du << TILE_HALVES
	ldy #dv << TILE_HALVES
	jsr touch_one
skip:
.endmacro
pool_touch:
	stz <k_touch
	stz <k_stop
	stz <k_near
	lda <c_x
	and #TILE_IN
	sta <k_u
	lda <c_y
	and #TILE_IN
	sta <k_v
	lda <c_x
	sec
	sbc #LIFT_HALVES - (2 << TILE_HALVES)
	.repeat TILE_HALVES
	lsr a
	.endrepeat
	sta <p_keep			; its column + 2: the map has a rim of two empty tiles
	lda <map_width
	clc
	adc #2
	cmp <p_keep
	bcc touch_none			; beside the room
	lda <c_y
	sec
	sbc #LIFT_HALVES - (2 << TILE_HALVES)
	.repeat TILE_HALVES
	lsr a
	.endrepeat
	sta <k_line
	lda <map_height
	clc
	adc #2
	cmp <k_line
	bcs :+
touch_none:
	rts
:	lda <k_line
	asl a
	tax
	lda f:ROW_START,x
	clc
	adc <p_keep
	sta <k_index
	TOUCH_TILE 0, 0
	TOUCH_TILE 1, 0
	lda <k_index
	clc
	adc <map_pitch
	sta <k_index
	TOUCH_TILE 0, 1
	TOUCH_TILE 1, 1
	lda <k_touch
	bne :+
	rts
:	lda <c_x			; where it is now
	and #.loword(~TILE_IN)
	clc
	adc <k_u
	sta <c_x
	lda <c_y
	and #.loword(~TILE_IN)
	clc
	adc <k_v
	sta <c_y
	rts

; touch_one: one tile of the class A, which begins X across and Y down from the first one. k_u, k_v: where the thing is, before and after its push
touch_one:
	stx <k_du
	sty <k_dv
	tay
	lda <k_u
	sec
	sbc <k_du
	sta <k_cu
	lda <k_v
	sec
	sbc <k_dv
	sta <k_cv
	cpy #CLASS_WATER
	beq touch_water
	cpy #CLASS_CURRENT
	bcs touch_current
	inc <k_near
	cpy #CLASS_BLOCK_WATER + 1
	bcs touch_a_slope
	jsr touch_block
	cpy #CLASS_BLOCK_WATER
	beq touch_water
	bra touch_back
touch_a_slope:	tya
	cpy #CLASS_SLOPE_WATER
	bcs :+
	sbc #CLASS_SLOPE - 1		; C = 0
	jsr touch_slope
	bra touch_back
:	sbc #CLASS_SLOPE_WATER		; C = 1
	jsr touch_slope
	; fall through
touch_water:				; 0x4710B0
	lda <k_cu
	sec
	sbc <k_side
	sbc #2 * 6			; it may borrow: 1/2 pixel, and only for places above 0
	bpl touch_back
	lda <k_cu
	clc
	adc <k_side
	clc
	adc #2 * 6 - 1
	bmi touch_back
	lda <k_cv
	sec
	sbc <k_up
	sec
	sbc #2 * 6
	bpl touch_back
	lda <k_cv
	clc
	adc <k_down
	clc
	adc #2 * 6 - 1
	bmi touch_back
	lda #TOUCHES_WATER
	tsb <k_touch
touch_back:
	lda <k_cu
	clc
	adc <k_du
	sta <k_u
	lda <k_cv
	clc
	adc <k_dv
	sta <k_v
	rts
touch_current:
	cpy #CLASS_CURRENT_WATER
	bcc :+
	lda #TOUCHES_WATER
	tsb <k_touch
:	rts

; touch_block: a block pushes the thing out by the side that is less than half a tile deep in it (0x4705C0). In and out: k_cu, k_cv = where the thing
; is from the middle of the tile. Out: k_touch, k_stop. Keeps Y
touch_block:
	lda <k_cv
	sec
	sbc <k_up
	sta <k_top
	sec
	sbc #EDGE
	bpl @above_below
	lda <k_cv
	clc
	adc <k_down
	clc
	adc #EDGE - 1
	bmi @above_below
	lda <k_cu
	sec
	sbc <k_side
	dec a
	cmp #HALF_TILE - 1		; its left side is in the right half of the block
	bcs @right_side
	lda #TOUCHES_LEFT
	tsb <k_touch
	lda <k_side
	adc #HALF_TILE			; C = 0
	sta <k_cu
@right_side:
	lda <k_cu
	clc
	adc <k_side
	clc
	adc #HALF_TILE - 1
	cmp #HALF_TILE - 1
	bcs @above_below
	lda #TOUCHES_RIGHT
	tsb <k_touch
	lda #.loword(-HALF_TILE)
	sbc <k_side			; C = 0: 1 less
	inc a
	sta <k_cu
@above_below:
	lda <k_cu
	sec
	sbc <k_side
	sec
	sbc #EDGE
	bpl @out
	lda <k_cu
	clc
	adc <k_side
	clc
	adc #EDGE - 1
	bmi @out
	lda <k_top
	dec a
	cmp #HALF_TILE - 1
	bcs @floor_side
	lda #TOUCHES_CEILING
	tsb <k_touch
	lda #STOPS
	tsb <k_stop
	lda <k_up
	adc #HALF_TILE			; C = 0
	sta <k_cv
@floor_side:
	lda <k_cv
	clc
	adc <k_down
	clc
	adc #HALF_TILE - 1
	cmp #HALF_TILE - 1
	bcs @out
	lda #TOUCHES_FLOOR
	tsb <k_touch
	lda #STOPS
	tsb <k_stop
	lda #.loword(-HALF_TILE)
	sbc <k_down			; C = 0: 1 less
	inc a
	sta <k_cv
@out:	rts

; touch_slope: A = 2 * 0 to 7: the ceilings $50 to $53, the ground $54 to $57 (0x470870 to 0x470FA0). In and out as touch_block
touch_slope:
	tax
	lda <k_cu
	clc
	adc #HALF_TILE - 1
	cmp #2 * HALF_TILE - 1		; its middle is over the tile
	bcs @out
	lda <k_cu
	cmp #$8000
	ror a
	eor f:slope_turns,x
	clc
	adc f:slope_from,x
	sta <k_line
	cpx #2 * 4
	bcs @ground
	lda <k_cv
	sec
	sbc <k_up
	sec
	sbc <k_line
	bpl @out
	lda <k_cv
	clc
	adc <k_down
	clc
	adc #HALF_TILE - 1
	bmi @out
	lda <k_line
	clc
	adc <k_up
	sta <k_cv
	lda #TOUCHES_CEILING
	tsb <k_touch
	lda #STOPS_UP
	tsb <k_stop
	rts
@ground:
	lda <k_cv
	clc
	adc <k_down
	clc
	sbc <k_line			; 1 less
	bmi @out
	lda <k_cv
	sec
	sbc <k_up
	sec
	sbc #HALF_TILE
	bpl @out
	lda <k_line
	sec
	sbc <k_down
	sta <k_cv
	lda #TOUCHES_FLOOR
	tsb <k_touch
	lda #STOPS_DOWN
	tsb <k_stop
@out:	rts

; pool_pushed: what pool_touch found for the thing X = p_at becomes its place and its speed. P_X and P_Y are where it is (a drop), or where it would have begun with this
; speed to be here now (smoke): so a push is added to them. A cloud that is stopped begins its way down anew. Keeps X. Changes A, Y, t_4
pool_pushed:
	ldx <p_at
	lda <k_touch
	and #TOUCHES_LEFT | TOUCHES_RIGHT
	beq @up_down
	lda <k_u
	sec
	sbc <c_edge			; where it was in its tile
	clc
	adc a:Q + P_X + 1,x
	sta a:Q + P_X + 1,x
@up_down:
	lda <k_touch
	and #TOUCHES_CEILING | TOUCHES_FLOOR
	beq @out
	lda <k_stop
	lsr a
	bcs @stops
	ldy a:Q + P_YS,x
	bmi :+
	and #STOPS_DOWN >> 1
	bra @stopped
:	and #STOPS_UP >> 1
@stopped:
	bne @stops
	lda <k_v
	sec
	sbc <c_line
	clc
	adc a:Q + P_Y + 1,x
	sta a:Q + P_Y + 1,x
@out:	rts
@stops:	stz a:Q + P_YS,x
	lda <c_y
	sta a:Q + P_Y + 1,x
	rts

; ---- Smoke: every cloud is pushed by walls. The original asks in every step.
; Here a cloud works out from its speed when one of its sides comes into another tile, and asks then: about four times in its life; and in every step while a block is so
; near that it may touch it. The age for that is the lowest byte of P_X, which the drawing does not read.
.macro CLOUD_TOUCH
	lda #CLOUD_BOX
	sta <k_side
	sta <k_down
	lda <c_x
	and #TILE_IN
	sta <c_edge
	lda <c_y
	and #TILE_IN
	sta <c_line
	jsr pool_touch
	ldy #CLOUD_ASKS
	lda <k_near
	beq :+
	ldy #CLOUD_NEAR
	lda <c_most			; many ask in this frame: every second one is enough
	cmp #CLOUD_FEW
	bcs :+
	ldy #2 * CLOUD_NEAR
:	sty <c_next
	jsr pool_pushed
	lda <c_x			; for cloud_next: tiles begin half a tile before their middle
	clc
	adc #HALF_TILE
	sta <c_x
	lda <c_y
	clc
	adc #HALF_TILE
	sta <c_y
.endmacro

; pool_walls: a cloud that flies, X, where it is at the end of this frame. Keeps X
pool_walls:
	stx <p_at
	lda a:Q + P_MORE,x
	tax
	lda f:smoke_way + 2,x
	sta f:FACTOR_1
	ldx <p_at
	lda a:Q + P_XS,x
	sta f:FACTOR_2
	nop				; the product is ready after 5 cycles
	nop
	lda f:PRODUCT + 2		; whole pixels
	asl a
	clc
	adc a:Q + P_X + 1,x
	sta <c_x
	lda a:Q + P_YS,x
	sta f:FACTOR_2
	nop
	nop
	lda f:PRODUCT + 2		; whole pixels
	asl a
	clc
	adc a:Q + P_Y + 1,x
	sta <c_y
	CLOUD_TOUCH
	lda #0
	bra cloud_next

; pool_push: a new cloud, X, which stands where it was made, perhaps in a wall. Keeps X
pool_push:
	jsr cloud_out
	lda #.loword(-2)		; it flies from the next frame on
	bra cloud_next
; cloud_out: out of the wall, no more: pool_settle does not want to know when, as the cloud's first step is still to come
cloud_out:
	stx <p_at
	lda a:Q + P_X + 1,x
	sta <c_x
	lda a:Q + P_Y + 1,x
	sta <c_y
	CLOUD_TOUCH
	rts

; cloud_next: when it asks again. A = 0, or -2 for a new one. Keeps X
.macro CLOUD_TIME speed, place, side
	.local @back, @way, @not
	lda a:Q + speed,x
	beq @not
	bmi @back
	tay				; how far the side that goes ahead is from the next tile, in 2 pixels; it stands just at it: 0
	lda <place
	clc
	adc #side - 1
	eor #TILE_IN
	bra @way
@back:	eor #$FFFF
	inc a
	tay
	lda <place
	sec
	sbc #side
@way:	and #TILE_IN - 3
	lsr a
	lsr a
	sta <c_line
	lda a:Q + P_MORE,x
	cmp #CLOUD_SLOWER
	tya
	bcc :+
	lsr a
:	lsr a
	lsr a
	lsr a
	lsr a
	and #$FFF8
	cmp #CLOUD_TIMES
	bcc :+
	lda #CLOUD_TIMES - 8
:	ora <c_line
	tax
	lda f:cloud_times,x
	and #$00FF
	ldx <p_at
	cmp <c_next
	bcs @not
	sta <c_next
@not:
.endmacro
cloud_next:
	pha
	CLOUD_TIME P_XS, c_x, CLOUD_BOX
	CLOUD_TIME P_YS, c_y, CLOUD_BOX
	pla
	clc
	adc <c_next
	clc
	adc a:Q + P_MORE,x
	xba
	and #$FF00
	sta <c_next
	lda a:Q + P_KIND,x
	and #$00FF
	ora <c_next
	sta a:Q + P_KIND,x
	rts

; pool_settle: behind pool_burst. All clouds that have not had their first step are pushed out of the walls and keep the speed they will have: where the original makes
; them before the objects meet the map, and their speed is drawn a step later. D = 0, DB = 0. Changes A, X, Y, t_*, w_masks to w_reached_y
pool_settle:
	phb
	phd
	pea .loword(^POOL * $0101)
	plb
	plb
	lda #LISTS
	tcd
	ldx <pool_base
@one:	cpx <pool_top
	bcs @done
	lda a:Q + P_KIND,x
	and #$00FF
	cmp #K_SMOKE_NEW
	beq :+
	cmp #K_SMOKE_UP_NEW
	bne @next
:	lda a:Q + P_YS,x
	pha
	jsr cloud_out
	pla
	sta a:Q + P_YS,x
@next:	txa
	clc
	adc #POOL_RECORD
	tax
	bra @one
@done:	pld
	plb
	rts

; ---- A new one

; The generator's next 15 bits, as random_next, but in line and with D = LISTS: 81 cycles. Changes X, Y, t_1.
.macro P_RANDOM
	lda #$43FD			; random.inc explains it
	sta FACTOR_1
	lda <seed
	sta FACTOR_2
	asl a
	sta <t_1
	lda <seed + 2
	adc #0
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc <t_1
	clc
	adc <seed
	sta <seed + 2
	sty <seed
	and #$7FFF
.endmacro

; A = the 15 bits of P_RANDOM -> 0 to most - 1, all equally often. C as it was
.macro P_BELOW most
	sta FACTOR_1
	lda #2 * (most)
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
.endmacro

; The first picture of a cloud, 0 to 4, all equally often: from the three highest bits of the 15 in A and the picture of the cloud before. Out: A = its number * ROW, C = 0
.macro P_FIFTH
	xba
	lsr a
	lsr a
	lsr a
	lsr a
	and #$0007
	clc
	adc f:pool_fifth
:	cmp #5
	bcc :+
	sbc #5
	bra :-
:	sta f:pool_fifth
	asl a
	asl a
.endmacro

; The parts of a new record at X, each a word: what takes a byte of the field beside it along writes that byte too
.macro P_PLACE				; x without its lowest byte, y without its highest
	lda <new_x + 1
	clc
	adc #POOL_LIFT << 8
	sta f:P + P_X + 1,x
	lda <new_y
	sta f:P + P_Y,x
.endmacro
.macro P_COUNT count			; the highest byte of y, P_TIMER = 0 or the upper byte of `count`
	lda <new_y + 2
	clc
	adc #POOL_LIFT
	and #$00FF
	.ifnblank count
	ora <count
	.endif
	sta f:P + P_Y + 2,x
.endmacro
.macro P_FRESH				; P_MORE and P_PARENT
	lda #0
	sta f:P + P_MORE,x
.endmacro
.macro P_SPEEDS
	lda <new_xspeed
	sta f:P + P_XS,x
	lda <new_yspeed
	sta f:P + P_YS,x
.endmacro
.macro P_IS kind			; the kind and the lowest byte of x. What it was before: free
	lda <(new_x - 1)
	and #$FF00
	ora #kind
	sta f:P + P_KIND,x
.endmacro
.macro P_SHOWS rows, row
	lda <rows
	.if (row) > 0
	clc
	adc #(row) * ROW
	.endif
	sta f:P + P_PIC,x
.endmacro

; pool_new: A = the kind that the type begins with (pool_kind_of), new_x, new_y, new_xspeed, new_yspeed, new_dir, new_parent as for
; create_object. DB = 0. Out: X = 0 and C = 0, whether it was made or not: there is no record to write to. Nothing is made when all places
; are in use. When POOL_NEW_MOST were made in this step smoke waits for the next one, as a burst's does. Changes A, Y, t_*.
pool_new:
	cmp #K_SMOKE_NEW
	bne @now
	ldx pool_made
	cpx #POOL_NEW_MOST
	bcc @now
	ldx #1				; one, exactly there
	lda #0
	tay
	jsr wait_noted
	ldx #0
	clc
	rts
@now:
	phd
	tay
	lda #LISTS
	tcd
	inc <pool_made
	ldx <pool_seek
@look:	cpx <pool_stop
	bcs pool_full
	lda f:P + P_KIND,x
	and #$00FF
	beq @free
	txa
	adc #POOL_RECORD		; C = 0
	tax
	bra @look
@free:	stx <p_at
	txa
	adc #POOL_RECORD		; C = 0
	sta <pool_seek
	cmp <pool_top
	bcc :+
	sta <pool_top
:	tyx
	jmp (pool_begins,x)
; pool_full: no place is free: the random numbers of what is not made are drawn all the same. Y = the kind
pool_full:
	tyx
	lda f:kind_draws,x
	and #$00FF
	cpx #K_RED_FALL
	bne :+
	ldx <new_dir
	bne pool_done			; only what swarms draws some
	ldx <new_parent
	beq pool_done
:	jsr seeds_on
	bra pool_done
kind_draws:				; by the kind, in every other byte
	.byte 0,0, 1,0, 0,0, 0,0, 0,0, 1,0, 0,0, 0,0, 0,0, 1,0, 0,0, 0,0, 0,0, 0,0, SWARM_DRAWS,0
	.assert K_SMOKE_NEW = 2 && K_UD_NEW = 10 && K_FAN = 18 && K_RED_FALL = 28, error, "kind_draws"
SWARM_DRAWS	= 3			; begin_red
; pool_unmade: the record is not wanted after all: its place is free for the next one. pool_done: the way out of pool_new
pool_unmade:
	ldx <p_at
	cpx <pool_seek
	bcs pool_done
	stx <pool_seek
pool_done:
	ldx #0
	pld
	clc
	rts

; What a new one of each kind begins with. In: p_at = the free place, new_*. Each ends at pool_done or pool_unmade
pool_begins:
	.addr pool_done, begin_smoke, pool_done, pool_done, pool_done, begin_ud, pool_done, begin_trail, begin_spin, begin_fan, begin_cloud, pool_done
	.addr begin_drop, pool_done, begin_red, pool_done, pool_done, pool_done, pool_done

; A drop of water, or of lava when its direction is right
begin_drop:
	ldx <p_at
	P_PLACE
	P_COUNT
	P_FRESH
	P_SPEEDS
	lda <new_dir
	beq @lava
	P_SHOWS pool_rest, ROW_DROP
	P_IS K_DROP
	jmp pool_done
@lava:	P_SHOWS pool_rest, ROW_DROP_LAVA
	P_IS K_DROP_LAVA
	jmp pool_done

; The two trails: they begin with their first picture and stand still
begin_trail:
	ldx <p_at
	P_SHOWS pool_rest, ROW_TRAIL
	P_IS K_TRAIL
	bra trail
begin_spin:
	ldx <p_at
	P_SHOWS pool_rest, ROW_SPIN
	P_IS K_SPIN
trail:	P_PLACE
	P_COUNT
	P_FRESH
	P_SPEEDS
	jmp pool_done

; Smoke with the direction left or up flies apart, any other stays as it was made. The original draws five random numbers; here one names all:
; 10 bits the way (the table thrown, made by make_kinds.py: 1,024 ways by the original's formula), 2 the count and 3 the picture
begin_smoke:
	P_RANDOM
	sta <t_6
	ldy <new_dir
	beq @stays
	cpy #DIR_UP + 1
	bcs @stays
	and #$03FF
	asl a
	asl a
	tax
	lda f:thrown + 2,x
	tay
	lda f:thrown,x
	ldx <p_at
	sta f:P + P_XS,x
	tya
	sta f:P + P_YS,x
	bra @picture
@stays:	ldx <p_at
	P_SPEEDS
@picture:
	P_PLACE
	lda <t_6
	and #$0C00
	lsr a
	lsr a
	sta <t_4
	P_COUNT t_4
	P_FRESH
	lda <t_6
	P_FIFTH
	adc <pool_fly			; C = 0
	ldy <new_dir
	cpy #DIR_UP
	beq @up
	sta f:P + P_PIC,x
	P_IS K_SMOKE_NEW
	bra @made
@up:	adc <pool_up_less		; C = 1: both are equal
	sta f:P + P_PIC,x
	P_IS K_SMOKE_UP_NEW
@made:
	.ifdef FRAME_BUSY
	lda f:pool_left
	beq :+
	lda f:P + P_KIND,x
	ora #K_FRESH
	sta f:P + P_KIND,x
:	.endif
	jmp pool_done
.assert ROW_SMOKE = 0, error, "Smoke's pictures are the first"

; pool_burst: X clouds of smoke (type 4) around new_x, new_y, each up to A pixels beside it and up to Y pixels above or below, A and Y at most 128;
; new_dir as for create_object. Like so many create_objects at random places, but in one loop: 400 cycles for a cloud, where that way takes 900.
; One random number names all: begin_smoke's 15 bits, 8 of them the place down as well (the ways stand in the table in no order, so nobody sees that),
; and the 8 bits below them the place across. The game's generator has gone on by X numbers when this ends, however many clouds were made in this step and whether
; there was a place: what waits draws from a number that its note has kept (W_SEED). So no enemy does anything else because a frame was long.
; A step takes pool_allow of them, more in a short frame and fewer in a long one, and none behind the mark of sh_clock
; (FRAME_CLOCK: 57 % of the frame are used). The rest waits in POOL_WAITS, and the next steps make it (pool_waiting): so a large burst comes in a few
; steps, and nothing is lost for want of time. When the pool is full the rest is given up, as the original does with a full list.
; D = 0, DB = 0. Keeps what the caller gave in new_*, but not new_type and new_place. Changes A, X, Y, t_*, h_1.
b_count		= t_2
b_wide		= t_3			; 2 * the reach + 1: how many places there are
b_high		= t_4
b_left		= t_5			; half pixels: the first of them, with POOL_LIFT
b_top		= t_7
b_first		= new_type		; the kind, and above it the lowest byte of x (nobody makes an object meanwhile)
b_rows		= new_place		; the first picture
b_low		= h_1			; the lowest byte of y
b_most		= t_8			; as many are asked for
W_COUNT		= 0			; 1 byte: what waits: how many clouds, 0 = nobody
W_DIR		= 1			; 1 byte: new_dir
W_REACH		= 2			; pixels beside it, and above that pixels up and down
W_X		= 4			; 3 bytes
W_Y		= 7			; 3 bytes
W_SEED		= 10			; bits 8 to 23 of the game's random number when it was noted
W_XS		= 12
W_YS		= 14
.assert POOL_NEW_MOST = POOL_BURST_MOST, error, "end_settled knows the first of them, pool_burst the other"
BURST_LARGE	= 8		; so many clouds in one step wait for the next step when the last frame took longer than this, in 16 cycles
BURST_BUSY	= 90000 / 16
BURST_AIM	= 100000 / 16	; behind a frame of 50,000 a step takes them all, behind one of 80,000 nine: what makes a great cloud often makes shots and changes tiles, too
pool_burst:
	pha
	.ifdef FRAME_CLOCK
	lda a:FRAME_CLOCK
	beq :+
	jmp burst_waits
:	txa
	clc
	adc pool_made
	cmp #BURST_LARGE		; a polish that breaks makes ten objects in this step besides, and the shot that broke it may end all of them in it
	bcc @now
	lda pool_allow			; Quote's end: his clouds are pushed out of the walls in this very step (end_settled, src/weapons/effects.s)
	cmp #POOL_BURST_MOST + 1
	beq @now
	lda a:FRAME_BUSY
	cmp #BURST_BUSY
	bcc @now
	jmp burst_waits
@now:	.endif
	lda pool_allow
	sec
	sbc pool_made
	bcs :+
	lda #0
:	sta b_most
	cpx b_most
	beq @all
	bcc @all
	jmp burst_waits_some
@all:	pla
; burst_makes: X clouds at once, as above: what has a place. In: A, Y = the reach
burst_makes:
	phd
	pha
	lda #LISTS
	tcd
	lda <pool_seek
	cmp <pool_stop
	bcs @no_place			; full: nothing below pool_seek is free
	stx <b_count
	txa
	bne :+
	jmp @none
@no_place:
	txa
	jsr seeds_on			; their numbers are drawn all the same
	jmp @none
:	clc
	adc <pool_made			; all that the loop does not end early for
	sta <pool_made
	tya
	sec
	rol a				; twice the reach + 1
	sta <b_high
	lda <new_y + 1
	clc
	adc #(POOL_LIFT << 8) + 1
	sec
	sbc <b_high
	sta <b_top
	pla
	sec
	rol a
	sta <b_wide
	lda <new_x + 1
	clc
	adc #(POOL_LIFT << 8) + 1
	sec
	sbc <b_wide
	sta <b_left
	lda <(new_x - 1)		; its lowest byte
	and #$FF00
	ora #K_SMOKE_NEW
	sta <b_first
	.ifdef FRAME_BUSY
	lda f:pool_left
	beq :+
	lda #K_FRESH
	tsb <b_first
:	.endif
	lda <new_y
	and #$00FF
	sta <b_low
	lda <pool_fly
	ldy <new_dir
	cpy #DIR_UP
	bne @rows_known
	tax
	lda #K_SMOKE_UP_NEW ^ K_SMOKE_NEW
	tsb <b_first
	.assert (K_SMOKE_UP_NEW & K_SMOKE_NEW) = K_SMOKE_NEW, error
	txa
	adc <pool_up_less		; C = 1: both are equal
@rows_known:
	sta <b_rows
	ldx <pool_seek
@look:	sep #$20			; the next free place: 9 cycles for one that is taken, so many look over eighty of them
	.a8
@four:	.repeat 4, k
	lda f:P + P_KIND + k * POOL_RECORD,x
	beq .ident(.sprintf("@found%d", k))
	.endrepeat
	rep #$21
	.a16
	txa
	adc #4 * POOL_RECORD		; C = 0
	tax
	cpx <pool_stop
	bcc @look
	ldx <pool_stop
	bra @full
	.a8
@found3:
	inc a				; so many places behind X. A was 0
@found2:
	inc a
@found1:
	inc a
@found0:
	rep #$20
	.a16
	and #$00FF
	beq @place_known
	.repeat 4
	asl a
	.endrepeat
	.assert POOL_RECORD = 16, error, "pool_burst counts them"
	stx <t_6
	adc <t_6			; C = 0
	tax
@place_known:
	cpx <pool_stop
	bcc @free
	ldx <pool_stop
	bra @full
@none:
	pla
	pld
	rts
@full:	lda <pool_made			; no place for the rest
	sec
	sbc <b_count
	sta <pool_made
	lda <b_count
	jsr seeds_on			; their numbers are drawn all the same
	ldx <pool_stop
@last:	stx <pool_seek			; X = behind the last one that was made, or behind some that stood there already
	cpx <pool_top
	bcc :+
	stx <pool_top
:	pld
	rts
@free:	stx <p_at
	P_RANDOM
	sta <t_6
	lda <seed + 1
	and #$00FF
	sta FACTOR_1
	lda <b_wide
	sta FACTOR_2
	ldx <p_at
	lda <b_first
	sta f:P + P_KIND,x
	lda PRODUCT + 1			; / 256
	asl a
	adc <b_left			; C = 0
	sta f:P + P_X + 1,x
	lda <t_6
	and #$00FF
	sta FACTOR_1
	lda <b_high
	sta FACTOR_2
	lda #0
	sta f:P + P_MORE,x		; and P_PARENT
	lda PRODUCT + 1			; / 256
	asl a
	adc <b_top			; C = 0
	xba
	tay
	and #$FF00
	ora <b_low
	sta f:P + P_Y,x
	lda <t_6
	and #$0C00
	lsr a
	lsr a
	sep #$20
	.a8
	tya				; the highest byte of y, and the count
	rep #$20
	.a16
	sta f:P + P_Y + 2,x
	lda <t_6
	P_FIFTH
	adc <b_rows			; C = 0
	sta f:P + P_PIC,x
	lda <new_dir
	beq @stays			; only left and up let it fly
	cmp #DIR_UP + 1
	bcs @stays
	lda <t_6
	and #$03FF
	asl a
	asl a
	tax
	lda f:thrown + 2,x
	tay
	lda f:thrown,x
	ldx <p_at
	bra @speed
@stays:	ldy <new_yspeed
	lda <new_xspeed
@speed:	sta f:P + P_XS,x
	tya
	sta f:P + P_YS,x
	txa
	clc
	adc #POOL_RECORD
	tax
	dec <b_count
	beq :+
	jmp @look
:	jmp @last

; More than this step takes. b_most of them come now, the rest waits. X = how many; A = the reach, on the stack; Y
burst_waits_some:
	lda b_most
	beq burst_waits
	txa
	sec
	sbc b_most
	pha				; so many wait
	lda 3,s
	phy
	ldx b_most
	jsr burst_makes
	ply
	plx
burst_waits:
	pla
	; wait_noted: X clouds are noted; when POOL_WAITS is full they are given up. A, Y = their reach. Keeps Y.
	; Changes A, X, t_1. The game's generator goes on by their numbers now
wait_noted:
	sta t_1
	txa
	beq @out
	phy
	pha
	tya
	xba
	ora t_1
	pha
	phx
	ldx pool_in
	txa
	clc
	adc #WAIT_RECORD
	and #WAIT_LAST
	ora pool_first
	cmp pool_out
	beq @full			; 31 bursts wait already, in Oside 15
	sta pool_in
	lda 1,s
	cmp #$0100
	bcc :+
	lda #$00FF			; W_COUNT is a byte. The pool has 128 places
	sta 1,s
:	lda new_dir
	xba
	ora 1,s
	sta f:POOL_WAITS + W_COUNT,x
	pla
	pla
	sta f:POOL_WAITS + W_REACH,x
	lda new_x
	sta f:POOL_WAITS + W_X,x
	lda new_x + 2
	sta f:POOL_WAITS + W_X + 2,x	; and a byte of y, for a moment
	lda new_y
	sta f:POOL_WAITS + W_Y,x
	lda new_y + 1
	sta f:POOL_WAITS + W_Y + 1,x
	lda seed + 1
	sta f:POOL_WAITS + W_SEED,x
	lda new_xspeed
	sta f:POOL_WAITS + W_XS,x
	lda new_yspeed
	sta f:POOL_WAITS + W_YS,x
	bra @drawn
@full:	pla
	pla
@drawn:	pla
	jsr seeds_on
	ply
@out:	rts
WAIT_RECORD	= 16
WAIT_LAST	= $1F0
WAITS_FEW	= POOL_WAITS_FEW - POOL_WAITS	; in Oside only the upper half of the round is walked: behind the last one it begins again there
.assert (WAITS_FEW & $1FF) = $100 && (POOL_WAITS_FEW & $FF) = 0, error, "The notes of the bursts go round by WAIT_LAST"

; seeds_on: the game's generator (random.s) goes on by A numbers at once, as if they had been drawn. n steps of seed * 214013 + 2531011 are one
; multiplication and one addition as well; the table has them for 1 to 15 and for 16, 32 to 240. For who does not make what the game asked for, or not in this step.
; 340 cycles, 190 when A is below 16; the great bursts of 256 twice that. DB = 0, any D. Changes A, X, Y, t_1

seeds_on:
	cmp #$0100
	bcc @below_256
	sbc #240
	pha
	lda #240
	jsr seeds_on
	pla
	bra seeds_on
@below_256:
	pha
	and #$000F
	beq :+
	asl a
	asl a
	asl a
	tax
	jsr @go
:	pla
	and #$00F0
	beq @done
	lsr a
	clc
	adc #16 * 8
	tax
@go:	lda f:seeds_table,x		; as NEXT_RANDOM: a negative lower half costs 1 more in the other upper half. For the table's own the table has it already
	sta FACTOR_1
	lda seed
	sta FACTOR_2
	asl a
	lda seed + 2
	adc #0
	tay
	lda PRODUCT
	clc
	adc f:seeds_table + 4,x
	pha
	lda PRODUCT + 2
	adc f:seeds_table + 6,x
	sty FACTOR_2			; FACTOR_1 stays
	sta t_1
	lda f:seeds_table + 2,x
	tay
	lda PRODUCT
	clc
	adc t_1
	sty FACTOR_1
	ldy seed
	sty FACTOR_2
	sta t_1
	pla
	sta seed
	lda PRODUCT
	clc
	adc t_1
	sta seed + 2
@done:	rts

.segment "ENGINE_DATA"
; Factor and addend of n steps, 4 bytes each. The factor's upper half is 1 more when its lower half is negative, for a multiplier that takes signed words
.macro SEEDS_ROW count
	FACTOR_N .set 1
	ADDEND_N .set 0
	.repeat count
	ADDEND_N .set (ADDEND_N * 214013 + 2531011) & $FFFFFFFF
	FACTOR_N .set (FACTOR_N * 214013) & $FFFFFFFF
	.endrepeat
	.word .loword(FACTOR_N), .loword(.hiword(FACTOR_N) + ((FACTOR_N >> 15) & 1)), .loword(ADDEND_N), .hiword(ADDEND_N)
.endmacro
seeds_table:
	.repeat 16, N
	SEEDS_ROW N
	.endrepeat
	.repeat 16, N
	SEEDS_ROW 16 * N
	.endrepeat
.segment "ENGINE"

; pool_allows: how many clouds of bursts a step may take. In the game also pool_late, and Z = 0 when the walk comes behind the frame. DB = 0. Changes A, X.
.segment "WALK"
pool_allows:
	lda smoke_first
	beq :+
	dec smoke_first
:
	.ifdef FRAME_BUSY
	lda a:FRAME_CLOCK
	beq :+				; 57 % of this frame are used already
	lda #POOL_BURST_LEAST
	bra @allow
:	lda #GREAT_AIM			; a boss's great burst, which hides him
	ldx smoke_first
	bne :+
	lda #BURST_AIM			; any other
:	sec
	sbc a:FRAME_BUSY		; what was left of the last frame, in 16 cycles
	bcs :+
	lda #0
:	.repeat 7
	lsr a				; a cloud is 500 cycles when it is made, 350 in each frame that shows it; so many again are left for what the step brings by chance
	.endrepeat
	cmp #POOL_BURST_LEAST
	bcs :+
	lda #POOL_BURST_LEAST
:	cmp #POOL_BURST_MOST
	bcc :+
	lda #POOL_BURST_MOST
:	.else
	lda #POOL_BURST_MOST
	.endif
@allow:	sta pool_allow
	.ifdef FRAME_BUSY
	lda a:FRAME_BUSY
	cmp #POOL_BUSY
	lda #1
	bcs @late
	lda f:pool_late
	beq @known
	lda pool_top
	beq @late			; nobody is there who could stand or jump
	lda #1
@late:	sta f:pool_late
@known:	.endif
	rtl
.segment "ENGINE"
; pool_waiting: the clouds that wait, the oldest first, as many as pool_allow says for this step. DB = 0, D = 0. Changes A, X, Y, t_*, h_1, w_1, w_2, new_*.
pool_waiting:
	ldx pool_out
	cpx pool_in
	bne @burst
	rts
@burst:	lda pool_seek
	cmp pool_stop
	bcc :+
	lda pool_in			; no place is free, and those that come when some are would belong to nothing any more: given up
	sta pool_out
	rts
:	lda pool_allow
	sec
	sbc pool_made
	beq @enough
	bcs @goes_on
@enough:
	rts				; enough for this step
@goes_on:
	pha
	lda f:POOL_WAITS + W_COUNT,x
	and #$00FF
	cmp 1,s
	bcs :+
	sta 1,s
:	lda f:POOL_WAITS + W_COUNT,x
	sec
	sbc 1,s				; so many come now
	sta f:POOL_WAITS + W_COUNT,x	; the direction above it stays
	and #$00FF
	sta t_1				; so many are left
	bne @this_one
	txa				; all of them: the next one's turn
	clc
	adc #WAIT_RECORD
	and #WAIT_LAST
	ora pool_first
	sta pool_out
@this_one:
	lda f:POOL_WAITS + W_X,x
	sta new_x
	lda f:POOL_WAITS + W_X + 2,x
	jsr @signed
	sta new_x + 2
	lda f:POOL_WAITS + W_Y,x
	sta new_y
	lda f:POOL_WAITS + W_Y + 2,x
	jsr @signed
	sta new_y + 2
	lda f:POOL_WAITS + W_DIR,x
	and #$00FF
	sta new_dir
	lda f:POOL_WAITS + W_XS,x
	sta new_xspeed
	lda f:POOL_WAITS + W_YS,x
	sta new_yspeed
	lda seed			; the game's own numbers are not touched by what is made now
	sta w_1
	lda seed + 2
	sta w_2
	lda f:POOL_WAITS + W_SEED,x
	sta seed
	clc
	adc t_1				; each part of a burst has others
	sta seed + 2
	lda f:POOL_WAITS + W_REACH,x
	pha
	xba
	and #$00FF
	tay
	pla
	and #$00FF
	plx
	jsr burst_makes
	lda w_1
	sta seed
	lda w_2
	sta seed + 2
	ldx pool_out
	cpx pool_in
	beq :+
	jmp @burst
:	rts
@signed:
	and #$00FF
	cmp #$0080
	bcc :+
	ora #$FF00
:	rts

; The Undead Core's smoke: one of nine speeds across
begin_ud:
	P_RANDOM
	P_BELOW 9
	asl a
	tax
	lda f:apart,x
	ldx <p_at
	sta f:P + P_XS,x
	lda <new_yspeed
	sta f:P + P_YS,x
	P_PLACE
	P_COUNT
	P_FRESH
	P_SHOWS pool_fly, ROW_UD
	P_IS K_UD_NEW
	jmp pool_done

; A drop in a current: one of three pictures, and one of five speeds the way it looks
begin_fan:
	P_RANDOM
	P_BELOW 15
	asl a
	asl a
	tax
	lda f:fan_ways,x
	sta <t_6
	lda f:fan_ways + 2,x
	clc
	adc <pool_rest
	adc #ROW_FAN * ROW
	ldx <p_at
	sta f:P + P_PIC,x
	P_PLACE
	P_COUNT
	P_FRESH
	P_IS K_FAN
	lda <new_dir
	lsr a
	bne @upright
	lda <t_6
	bcc :+				; to the left
	eor #$FFFF
	inc a
:	sta f:P + P_XS,x
	lda <new_yspeed
	sta f:P + P_YS,x
	jmp pool_done
@upright:
	lda <t_6
	bcs :+				; upwards
	eor #$FFFF
	inc a
:	sta f:P + P_YS,x
	lda <new_xspeed
	sta f:P + P_XS,x
	jmp pool_done

; A cloud: the direction says which of the four it is and whether it rises or flies to the left
begin_cloud:
	ldx <p_at
	P_PLACE
	P_COUNT
	P_FRESH
	P_SPEEDS
	P_IS K_CLOUD_NEW
	lda <new_dir
	and #$0007
	asl a
	tax
	lda f:cloud_rows,x
	clc
	adc <pool_rest
	tay
	lda f:cloud_speeds,x
	cpx #2 * 4
	ldx <p_at
	bcs @across
	sta f:P + P_YS,x
	bra @set
@across:
	sta f:P + P_XS,x
@set:	tya
	sta f:P + P_PIC,x
	jmp pool_done
CLOUD_1 = SPEED($1000)
CLOUD_2 = SPEED($800)
CLOUD_3 = SPEED($400)
CLOUD_4 = SPEED($200)
CLOUD_5 = SPEED($100)
CLOUD_6 = SPEED($80)
cloud_speeds:				; by the engine's direction: the original's 0, 1, 2 are 1, 2, 0
	.word .loword(-CLOUD_3), .loword(-CLOUD_1), .loword(-CLOUD_2), .loword(-CLOUD_4)
	.word .loword(-CLOUD_3), .loword(-CLOUD_4), .loword(-CLOUD_5), .loword(-CLOUD_6)
cloud_rows:
	.word (ROW_CLOUD + 2) * ROW, ROW_CLOUD * ROW, (ROW_CLOUD + 1) * ROW, (ROW_CLOUD + 3) * ROW
	.word ROW_CLOUD * ROW, (ROW_CLOUD + 1) * ROW, (ROW_CLOUD + 4) * ROW, (ROW_CLOUD + 5) * ROW

; Red energy: down or up it drips, right it swarms around new_parent
begin_red:
	ldx <p_at
	lda <new_dir
	beq @swarm
	cmp #DIR_DOWN
	beq @fall
	cmp #DIR_UP
	beq @rise
@none:	jmp pool_unmade
@full:	lda #SWARM_DRAWS
	jsr seeds_on
	jmp pool_done
@fall:	P_IS K_RED_FALL
	bra :+
@rise:	P_IS K_RED_RISE
:	P_PLACE
	P_COUNT
	P_FRESH
	P_SPEEDS
	P_SHOWS pool_rest, ROW_RED
	jmp pool_done
@swarm:	lda <new_parent
	beq @none
	; The Doctor's ghost makes 151 of them, more than there are places. So they begin behind the lowest POOL_OTHERS ones, which stay free for smoke
	; and the like: those are drawn first, too. Only the place behind the highest one is asked for: they end all at once, and a search would walk over all of them
	lda <pool_base
	clc
	adc #POOL_OTHERS * POOL_RECORD
	sta <p_at
	cpx <p_at
	bcs @there
	stx <pool_seek			; the one that pool_new found stays free
	cmp <pool_top
	bcs :+
	lda <pool_top
:	cmp <pool_stop
	bcs @full
	sta <p_at
	tax
	adc #POOL_RECORD		; C = 0
	sta <pool_top
@there:	stx <p_at
	P_PLACE
	P_SHOWS pool_rest, ROW_RED
	P_IS K_RED_SWARM_NEW
	; Its first speeds: -$200 to $200 three times
	P_RANDOM
	jsr @speed
	ldx <p_at
	sta f:P + P_XS,x
	; How slowly it turns: 16 to 51. The pull is $200 / that. And from what is left of the same number its limit: $80 to $100
	P_RANDOM
	sta FACTOR_1
	lda #2 * 36
	sta FACTOR_2
	lda #RED_LIMIT_MOST - RED_LIMIT + 1
	tay
	lda PRODUCT + 2
	pha
	lda PRODUCT
	lsr a
	sta FACTOR_1
	sty FACTOR_2
	pla
	clc
	adc #16
	tax
	lda PRODUCT			; the upper 17 bits of 32
	asl a
	lda PRODUCT + 2
	rol a
	adc #RED_LIMIT			; C = 0
	.if RED_LIMIT_MOST > 255	; only at 50 steps, where the game has no pool
	cmp #256
	bcc :+
	lda #255
:
	.endif
	sta <t_4
	lda <new_parent
	asl a
	and #$FF00			; the number of its record
	ora <t_4
	sta <t_4
	lda #RED_PULL
	jsr divide
	dec a				; as the step wants it
	xba				; it is below 256: the upper byte is for P_TIMER
	sta <t_6
	ldx <p_at
	lda <t_4
	sta f:P + P_MORE,x
	P_COUNT t_6
	P_RANDOM
	jsr @speed
	ldx <p_at
	sta f:P + P_YS,x
	jmp pool_done
@speed:	sta FACTOR_1			; A = 0 to 32767: one of 1,025 numbers, less 512, times 3
	lda #2 * 1025
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	sec
	sbc #512
	sta FACTOR_1
	lda #3 * RED_START
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	cmp #$8000
	ror a
	rts

.segment "ENGINE_DATA"
; How far smoke has come after so many frames, in 1/128 of its first speed: the sum of (20 / 21) ^ n, as its routine (objects/004_smoke.inc) slows it
; down in each frame. Times a speed in 1/512 pixel, the upper word is whole pixels. make_kinds.py writes the two tables. The drawing reads it too
smoke_way:
	.if STEPS = 50
	.incbin "smoke50.bin"
	.else
	.incbin "smoke60.bin"
	.endif
; 2 * the frames until a cloud of the speed 128 * n has flown 2 * m pixels: 16 rows of 8. make_kinds.py, small_things
cloud_times:
	.if STEPS = 50
	.incbin "cloud50.bin"
	.else
	.incbin "cloud60.bin"
	.endif
CLOUD_TIMES	= 16 * 8
.assert * - cloud_times = CLOUD_TIMES, error
; $50 to $57: the slope's line, in half pixels from the middle of its tile, is half of how far across the thing is, turned round (and 1 less) for those that rise to the right, + this
slope_turns:	.word $FFFF, $FFFF, 0, 0, 0, 0, $FFFF, $FFFF
slope_from:	.word 9, .loword(-7), .loword(-8), 8, .loword(-8), 8, 9, .loword(-7)
; Made by make_kinds.py, small_things
.if STEPS = 50
thrown:		.incbin "thrown50.bin"
fan_ways:	.incbin "fan50.bin"
apart:		.incbin "apart50.bin"
.else
thrown:		.incbin "thrown60.bin"
fan_ways:	.incbin "fan60.bin"
apart:		.incbin "apart60.bin"
.endif
.segment "WALK"			; seldom called: not in the engine's bank, which is full

; pool_unborn: the game stands, and smoke was made since its last step (main asks pool_made): by a block that a script changes, or by one that died behind
; that step. The original draws a cloud when it has moved once, so none of them is seen before the game goes on. DB = 0. Changes A, X
pool_unborn:
	ldx pool_top
	beq @done
	cpx pool_base
	beq @done
@one:	txa
	sec
	sbc #POOL_RECORD
	tax
	lda f:P + P_KIND,x
	and #$00FF
	cmp #K_SMOKE_NEW
	bne @no_smoke
	lda f:P + P_KIND,x
	eor #K_SMOKE_UNSEEN ^ K_SMOKE_NEW
	sta f:P + P_KIND,x
	lda f:P + P_Y + 1,x
	eor #UNSEEN
	sta f:P + P_Y + 1,x
@no_smoke:
	cpx pool_base
	bne @one
@done:	rtl
.segment "ENGINE"

; pool_clear: no small thing is left, and the room's pool is where its map leaves the place: 128 behind it, or 64 at POOL when the map is too large for
; that (Oside). map_pitch and map_height are the room's. DB = 0. Changes A, X, Y.
pool_clear:
	jsl far_pool_clear
	rts
.segment "WALK"
far_pool_clear:
	stz pool_top
	stz pool_made
	stz smoke_first
	lda #POOL_BURST_MOST
	sta pool_allow
	lda map_pitch
	sta FACTOR_1
	lda map_height
	clc
	adc #4				; 2 empty rows above it, 2 below
	sta FACTOR_2
	ldx #0
	ldy #POOL_FEW * POOL_RECORD
	lda PRODUCT
	cmp #POOL_LARGE - WALL_MAP + 1
	lda #POOL_WINDOW
	bcs :+
	ldx #LARGE
	ldy #LARGE + POOL_SIZE
	lda #.loword(WINDOW + (POOL_LARGE & $1FFF) - LARGE)
:	stx pool_base
	stx pool_seek
	sty pool_stop
	sta pool_window
	lda #0
	cpx #0
	bne @notes
	lda #WAITS_FEW
@notes:	sta pool_first
	sta pool_in
	sta pool_out
@each:	lda #0
	sta f:P + P_KIND,x
	lda #.loword(pool_free)
	sta f:P + P_PIC,x
	txa
	clc
	adc #POOL_RECORD
	tax
	cpx pool_stop
	bcc @each
	lda pool_base
	beq :+				; behind the small one the effects begin
	lda #0
	sta f:P + P_KIND,x
	lda #.loword(pool_free)
	sta f:P + P_PIC,x
:	rtl
.segment "ENGINE"

; pool_delete: all small things of type A are gone (type_delete). Keeps A. Changes X, Y, t_*. 24 cycles when the pool does not have the type
pool_delete:
	tax
	lda f:pool_kind_of,x
	and #$00FF
	beq @none
	jsl far_pool_delete
@none:	txa
	rts
.segment "WALK"
far_pool_delete:
	sta t_1
	phx
	tax
	lda f:pool_last_kind,x
	sta t_2				; above the last one of the type
	ldx pool_top
	beq @done
@one:	txa
	sec
	sbc #POOL_RECORD
	tax
	lda f:P + P_KIND,x
	and #$00FF
	cmp t_1
	bcc @next
	cmp t_2
	bcs @next
	; As one that ends in its step: the kind goes, the rest of the record stays
	lda f:P + P_KIND,x
	and #$FF00
	sta f:P + P_KIND,x
	lda #.loword(pool_free)
	sta f:P + P_PIC,x
	cpx pool_seek
	bcs @next
	stx pool_seek
@next:	cpx pool_base
	bne @one
@done:	plx
	rtl
.segment "ENGINE"
; For the kind that a type begins with: 1 more than its last one (pool_delete)
pool_last_kind:
	.word 0, K_SMOKE_UP + 1, 0, 0, 0, K_UD + 1, 0, K_TRAIL + 1, K_SPIN + 1, K_FAN + 1, K_CLOUD + 1, 0, K_DROP_LAVA + 1, 0, K_RED_SWARM + 1, 0, 0, 0, 0

; pool_kind_of: for each type the kind that a new one begins with, 0 = this type is an object. make_objects.py has the same list (POOLED)
pool_kind_of:
	.repeat 361, N
	.if N = TYPE_CLOUD
	.byte K_SMOKE_NEW
	.elseif N = TYPE_WATER_DROP
	.byte K_DROP
	.elseif N = TYPE_FAN_DROP
	.byte K_FAN
	.elseif N = TYPE_DOCTOR_SHOT_TRAIL
	.byte K_TRAIL
	.elseif N = TYPE_RED_ENERGY
	.byte K_RED_FALL
	.elseif N = TYPE_UD_SPINNER_TRAIL
	.byte K_SPIN
	.elseif N = TYPE_UD_SMOKE
	.byte K_UD_NEW
	.elseif N = TYPE_LARGE_CLOUD
	.byte K_CLOUD_NEW
	.else
	.byte 0
	.endif
	.endrepeat
