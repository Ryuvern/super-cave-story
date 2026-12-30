; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The camera in scenes: it goes with whoever walks or speaks, so that our smaller picture does not lose him. The table of the people is cast.inc.
;
; The camera itself (view.s) does what it does in play. This adds a lean: how far the picture stands beside the camera, 0 in play. A script that has an entry in the table begins it
; (camera_event); while it holds his controls the lean grows as far as the one who walks or speaks needs, MARGIN pixels from the picture's edge; when nobody does any more, or the script is over, it
; goes back to 0 softly. The picture never leaves the original's of 320 x 240, which hangs on the camera, and so never the room.
; Who begins a walk that ends beside our picture has his way in the table, too (PAN): then the picture goes slowly and evenly from the walk's first pixels on to where it has to be at its end, and is there when he is.
;
; SA-1, A and X 16 bits, DB = 0. What scripts and rooms call takes any D; all others here run with D = PLAYER_PAGE. A, X and Y are lost unless a
; line says otherwise.
; Of the variables in player.inc only cam_cast and those from lean_x to lean_rest hold anything from one step to the next. The others share their
; words with parts that need them at another time. The lists who_at, who_walks and who_speaks last, too.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.include "original.inc"
.import script_mode : abs, box_on : abs, box_face : abs
.global scene_lean, camera_event, lean_none

AWAY		= 8			; who was in the original's picture and is so far outside of it is gone, though he still walks
STIR		= 4			; so far from where he rested he is on his way; who only hovers is not
T_ACTIVE	= 25 * STEPS / 50	; he counts as walking so long after his last STIR pixels
T_SPEAKS	= 25 * STEPS / 50	; he speaks for so long before the picture leaves another one for him
T_PAUSE		= 10 * STEPS / 50	; ... unless that one has been quiet for so long
T_FALLS		= 12 * STEPS / 50	; the picture goes up or down only for one who has been too near to that edge for longer: who falls into the room or jumps out of it is through before
NO_FACE		= 255			; in the table: he speaks when the box shows no face
BETWEEN		= SCREEN_W / 2 - MARGIN	; in the table as half his width: the picture does not go with him. It goes where the middle between Quote and him is in its own, and stands there until he is gone
GAIN		= (46 * 50 * 50 + STEPS * STEPS / 2) / (STEPS * STEPS)	; speed won or lost in a step, 1/256 pixel
FASTEST		= 1024 * 50 / STEPS
STEADY		= 192			; so near, 1/256 pixel, he keeps his pixel on the screen
LEAN_MOST	= 120			; it is counted in 1/256 pixel, 16 bits. A held picture may stand further than that beside the original's: then this is the limit
CELLS		= 130			; the table of speeds: one for each half pixel of the way that is left; the last one is the fastest and serves for more, too
PAN_CELLS	= 64			; a walk with a PAN is looked at in so many parts
PAN_NEAR	= 2			; pixels: so near he is there
ONE_WALK	= 8			; pixels: no camera goes so far in a step
PAN_FINE	= 32			; K of such a walk is PAN_CELLS / 2 x 65536 / its pixels: 65536 / its pixels alone would lose too much

; ---- What he was doing: for each of the entry's people, two bytes in each list. Bank $41
MOST		= 4
.segment "BWREST2" : far
who_at:		.res 2 * MOST		; the pixel where he rested, x and y, the low byte of each: nobody goes 256 pixels in a step
who_walks:	.res 2 * MOST		; steps that he still counts as walking; the high byte: WAS_SHOWN, SETS_OUT, IS_THERE
who_speaks:	.res 2 * MOST		; steps that he has spoken, T_SPEAKS at most; the high byte: where he looks
half_way	= who_at + 2 * MOST - 2	; BETWEEN: half the way from Quote to him, when he came. So such an entry has fewer than MOST people
	.assert * - who_at <= 24, error, "Work RAM in the cartridge is scarce"
WAS_SHOWN	= $01			; he was in the original's picture
SETS_OUT	= $02			; he has been where his PAN begins, and not yet where it ends: only then is it that walk, and not another one between the two places
IS_THERE	= $80

.segment "ENGINE_DATA"
; The table: for each script that has one: room, how many people, event; then for each of them his place in the room's list, the number of his face, half his width and height, and his walk's number x PAN_SIZE, or 0
.macro CAST room, event, people
	.assert (people) <= MOST, error, "CAST: too many people"
	.byte room, people
	.word event
CAST_PEOPLE .set people
.endmacro
.macro WHO place, face, across, down, pan
	.assert (across) <> BETWEEN || CAST_PEOPLE < MOST, error, "WHO: half_way needs the last one's place"
	.word place
	.ifblank pan
	.byte face, across, down, 0
	.else
	.byte face, across, down, (pan) * PAN_SIZE
	.endif
.endmacro
; A walk that ends beside the picture: its number (1, 2, ...), the pixels of the room at which it begins and ends
.macro PAN number, begin, end
	.assert * - pans = ((number) - 1) * PAN_SIZE, error, "PAN: one after the other, from 1 on"
	.if (end) > (begin)
	.word (begin) + CORNER, (end) + CORNER, PAN_FINE * 65536 / ((end) - (begin))
	.else
	.word (begin) + CORNER, (end) + CORNER, .loword(-(PAN_FINE * 65536 / ((begin) - (end))))
	.endif
	.assert (end) - (begin) >= 80 || (begin) - (end) >= 80, error, "PAN: too short for 15 bits"
.endmacro
CAST_HEAD	= 4
WHO_SIZE	= 6
PAN_SIZE	= 6
casts:	.word 0				; no script stands at 0
CASTS_FIRST	= * - casts
.include "cast.inc"
CASTS_END	= pans - casts
; How fast it goes in each part of such a walk. The picture's way is a part of its whole way as 3uu - 2uuu when he has gone the part u of his: it begins and ends without a jerk and is never faster than one and
; a half times its mean. So it goes 6u / ((1 - u)(1 + 2u)) of what is left of it while he goes his whole way once: x 256, and x 5/6 at 60 steps, in which he goes 5/6 pixel
pan_shares:
.repeat PAN_CELLS, CELL
	PAN_SHARE .set 6 * (2 * CELL + 1) * 128 * 256 * 50 / (STEPS * (127 - 2 * CELL) * (130 + 4 * CELL))
	.if PAN_SHARE > $7FFF
	.word $7FFF
	.else
	.word PAN_SHARE
	.endif
.endrepeat

; Scripts in which the picture stands: room, event, and the room pixel at its left edge: it stands there from the script's first step until Quote has the controls, whatever the script does with its camera.
; 0: as anywhere, but it stands although he whom it shows leaves it
.macro STANDS_IN room, event, left
	.word room, event, left
.endmacro
stills:	STANDS_IN 3, 200, 40		; Sue and the egg No. 00: the egg is in the middle of the room and of the picture, and she and Quote stay in it, wherever they stand and walk
	STANDS_IN 6, 600, 3384		; they come out of the house and race off, and the picture does not move at all. The house's door, the scooter wherever it goes, and Quote
	STANDS_IN 64, 400, 0		; she flies out through the ceiling
	STANDS_IN 70, 330, 0		; she jumps off the balcony, out to the left
STILLS_END	= * - stills

; The fastest speed that still comes to rest in that way when it loses GAIN in each step: speed x (speed + GAIN) / (2 x GAIN)
SPEED_NOW .set 0
lean_speeds:
.repeat CELLS, CELL
	.repeat 110
	.if (SPEED_NOW + 1) * (SPEED_NOW + 1 + GAIN) <= 2 * GAIN * CELL * 128 && SPEED_NOW < FASTEST
SPEED_NOW .set SPEED_NOW + 1
	.endif
	.endrepeat
	.word SPEED_NOW
.endrepeat
.segment "ENGINE"
.a16
.i16

; camera_event: a script begins, in this room or behind the door that leads to it: whom does the camera know in it? In: A = event, X = room * 2. DB = 0, any D. Changes A, X, Y.
camera_event:
	sta event_asked
	txa
	lsr a
	sta room_asked
	lda f:cam_held
	and #HOLDS
	sta f:cam_held
	ldx #0
@still:	lda f:stills,x
	cmp room_asked
	bne @next_still
	lda f:stills + 2,x
	cmp event_asked
	bne @next_still
	lda f:stills + 4,x
	beq @leaves
	sta f:hold_x
	.if STEPS = 60
	stz cam_share			; follow_other in view.s, not the usual way
	.endif
	lda #STILL
	bra @set
@leaves:
	lda f:cam_held
	ora #LEAVES
@set:	sta f:cam_held
	bra @people
@next_still:
	txa
	clc
	adc #6
	tax
	cpx #STILLS_END
	bcc @still
@people:
	ldx #CASTS_FIRST
@next:	lda f:casts,x
	and #$00FF
	cmp room_asked
	bne @other
	lda f:casts + 2,x
	cmp event_asked
	beq @there
@other:	txa
	clc
	adc #CAST_HEAD
	tay
	lda f:casts,x
	xba
	and #$00FF
	tax				; his people
	tya
:	adc #WHO_SIZE			; C = 0
	dex
	bne :-
	tax
	cpx #CASTS_END
	bcc @next
	lda cam_cast
	beq :+
	lda #GOES_HOME			; the script before this one had an entry
	sta cam_cast
:	rtl
@there:	stx cam_cast
	lda #NOBODY
	sta lean_who
	stz lean_rest
	ldx #2 * MOST - 2
@new:	lda #0
	sta f:who_walks,x
	sta f:who_speaks,x
	dex
	dex
	bpl @new
	rtl
event_asked	= rx			; free between two steps of the walls
room_asked	= ry

; lean_none: a room begins: the camera stands where it would, and nothing is on its way. DB = 0, any D. Changes A.
lean_none:
	.repeat 2, N
	stz lean_x + 2 * N
	stz lean_at + 2 * N
	stz lean_speed + 2 * N
	stz lean_goal + 2 * N
	stz lean_there + 2 * N
	.endrepeat
	lda #NOBODY
	sta lean_who
	sta lean_kept
	stz lean_rest
	stz lean_near
	lda cam_cast
	inc a
	.assert GOES_HOME = $FFFF, error, "lean_none"
	bne :+
	stz cam_cast
:	rts

HALF_QUOTE	= 8

; original_x, original_y: where the original's picture begins when ours begins at pixel A: `spare` more on either side, but inside of the room.
; A = it. Changes by
.macro ORIGINAL_AT spare, most
	.local known, inside
	pha
	lda <most			; its last place in the room
	sec
	sbc #2 * (spare)
	bmi :+
	cmp #EDGE
	bcs known
:	lda #EDGE
known:	sta <highest
	pla
	sec
	sbc #spare
	bmi :+
	cmp #EDGE
	bcs inside
:	lda #EDGE
inside:	cmp <highest
	bcc :+
	lda <highest
:	rts
.endmacro
original_x:	ORIGINAL_AT SPARE_W, cam_most_x
original_y:	ORIGINAL_AT SPARE_H, cam_most_y

; LEAN_ONE n, spare, size, margin, player, most: one direction, n = 0 or 2. In: view_x + n, lean_who, and with somebody lean_him, lean_half.
; The numbers are pixels of a room: 15 bits hold every difference, and its sign is right.
lowest		= bx			; what the lean may be, so that our picture stays within the original's
from		= rx			; the picture may begin from here ...
until		= ry			; ... to here, and shows him with his margin
way		= rx			; how far it still is, 1/256 pixel
steady		= rx			; the lean with which he keeps his place on the screen
.macro LEAN_ONE n, spare, size, margin, player, original
	.local low_known, rested, moves, alone, falls, limits, way_known, further, back, slower, speeds, bounded, stays, tries, shown
	lda <lean_base + n
	jsr original
	sec
	sbc <view_x + n
	sta <lowest
	clc
	adc #2 * (spare)
	bpl :+
	lda #0				; the camera itself may lie a pixel over the edge, as in play: that stays
:	cmp #LEAN_MOST
	bcc :+
	lda #LEAN_MOST
:	sta <highest
	lda <lowest
	bmi :+
	stz <lowest
	bra low_known
:	cmp #.loword(-LEAN_MOST)
	bcs low_known
	lda #.loword(-LEAN_MOST)
	sta <lowest
low_known:
	lda <lean_who
	bpl :+
	ldx #0				; back to Quote
	.if n = 2
	stz <lean_near
	.endif
	jmp rested
:	lda <lean_him + n
	clc
	adc <lean_half + n
	clc
	adc #.loword((margin) - (size))
	sta <from
	lda <lean_him + n
	sec
	sbc <lean_half + n
	sec
	sbc #margin
	sta <until
	ldx <lean_goal + n
	txa
	clc
	adc <lean_see + n
	sta <lean_place			; where the picture is on its way to
	sec
	sbc <from
	bmi moves
	lda <until
	sec
	sbc <lean_place
	bmi moves
	.if n = 2
	stz <lean_near
	.endif
	jmp limits			; he is inside then: it stays with that, even if Quote is not
moves:	; Quote, too, if both fit and he is in the original's picture
	lda player + 1
	cmp #$8000
	ror a
	clc
	adc #.loword(CORNER + HALF_QUOTE + (margin) - (size))
	tay				; from
	sec
	sbc <lean_edge + n
	sec
	sbc #.loword(HALF_QUOTE + (margin) - (size))
	cmp #(size) + 2 * (spare)
	bcs alone
	tya
	clc
	adc #(size) - 2 * (margin) - 2 * HALF_QUOTE
	sta <lean_both			; until
	sec
	sbc <until
	bmi :+
	lda <until
	sta <lean_both
:	tya
	sec
	sbc <from
	bpl :+
	ldy <from
:	tya
	sec
	sbc <lean_both
	beq :+
	bpl alone
:	sty <from
	lda <lean_both
	sta <until
alone:	ldx <lean_place			; the nearest place that does it
	txa
	sec
	sbc <from
	bpl :+
	ldx <from
:	txa
	sec
	sbc <until
	bmi :+
	ldx <until
:	txa
	sec
	sbc <lean_see + n
	tax
	.if n = 2
	cpx <lean_goal + n
	beq falls
	inc <lean_near
	lda <lean_near
	cmp #T_FALLS + 1
	bcs limits
	ldx <lean_goal + n		; not yet
	bra limits
falls:	stz <lean_near
	.endif
limits:	; what the lean may be when the camera has come to rest
	lda <lean_edge + n
	sec
	sbc <lean_see + n
	bmi :+
	lda #0
:	sta <from
	txa
	sec
	sbc <from
	bpl :+
	ldx <from
:	lda <lean_edge + n
	clc
	adc #2 * (spare)
	sec
	sbc <lean_see + n
	bpl :+
	lda #0
:	sta <from
	txa
	sec
	sbc <from
	bmi rested
	ldx <from
rested:	; ... and what it may be now
	txa
	sec
	sbc <lowest
	bpl :+
	ldx <lowest
:	txa
	sec
	sbc <highest
	bmi :+
	ldx <highest
:	stx <lean_goal + n

	; It goes there: it wins GAIN in each step, and brakes in time
	lda <lowest			; the camera itself may have gone on to an edge
	xba
	and #$FF00
	sta <lean_place
	lda <highest
	xba
	and #$FF00
	sta <lean_both
	lda <lean_at + n
	sec
	sbc <lean_place
	bpl :+
	lda <lean_place
	sta <lean_at + n
:	lda <lean_at + n
	sec
	sbc <lean_both
	bmi :+
	lda <lean_both
	sta <lean_at + n
:	txa
	xba
	and #$FF00
	tay
	sec
	sbc <lean_at + n
	bvc way_known				; further than 16 bits hold
	bmi :+
	lda #$8001
	bra way_known
:	lda #$7FFF
way_known:
	sta <way
	clc
	adc #128
	cmp #257
	bcs further			; more than half a pixel
	lda <lean_speed + n
	clc
	adc #2 * GAIN
	cmp #4 * GAIN + 1
	bcs further			; or too fast
	sty <lean_at + n
	stz <lean_speed + n
	bra bounded
further:
	lda <way
	bmi back
	.if n = 0
	jsr pan_speed
	.else
	jsr speed_for
	.endif
	bra speeds
back:	eor #$FFFF
	inc a
	.if n = 0
	jsr pan_speed
	.else
	jsr speed_for
	.endif
	eor #$FFFF
	inc a
speeds:	sec
	sbc <lean_speed + n
	bmi slower
	cmp #GAIN
	bcc :+
	lda #GAIN
	bra :+
slower:	cmp #.loword(-GAIN)
	bcs :+
	lda #.loword(-GAIN)
:	clc
	adc <lean_speed + n
	sta <lean_speed + n
	clc
	adc <lean_at + n
	sta <lean_at + n
	sec
	sbc <lean_place
	bpl :+
	lda <lean_place
	sta <lean_at + n
	stz <lean_speed + n
:	lda <lean_at + n
	sec
	sbc <lean_both
	beq bounded
	bmi bounded
	lda <lean_both
	sta <lean_at + n
	stz <lean_speed + n
bounded:
	; The pixel. As long as it is nearly right he keeps his place on the screen: he and the picture reach the next one at different moments, and he would go to and fro
	lda <lean_goal + n		; at the edge it cannot go with him, and does not go back a pixel for him either
	cmp <lowest
	beq stays
	cmp <highest
	beq stays
	lda <lean_who
	bmi stays
	cmp <lean_kept
	bne stays
	.if n = 0
	lda <lean_pan			; it goes slower than he walks: pixel by pixel, as evenly as its own way
	bne stays
	.endif
	lda <lean_him + n
	sec
	sbc <view_x + n
	sec
	sbc <lean_there + n
	bra tries
stays:	lda <lean_x + n
tries:	sta <steady
	lda <lean_at + n		; to the nearest
	clc
	adc #128
	xba
	and #$00FF
	eor #$0080
	sec
	sbc #$0080
	tax
	sec
	sbc <steady
	inc a
	cmp #3
	bcs shown			; more than a pixel from it
	lda <steady
	xba
	and #$FF00
	sec
	sbc <lean_at + n
	clc
	adc #STEADY
	cmp #2 * STEADY + 1
	bcs shown
	ldx <steady
shown:
	.if n = 0
	.local even, less, more
	lda <lean_pan
	beq even
	ldy <lean_goal
	beq even
	; On such a walk the camera of play may still be coming to rest behind his last step. When a pixel of its falls together with one of the lean's, or it goes a pixel back, the lean waits a step: at most this one pixel
	txa				; how far the picture would go in this step: his place there is the walk's end, it does not move
	clc
	adc <lean_there
	clc
	adc <view_x
	sec
	sbc <lean_him
	beq even
	bmi :+
	cmp #ONE_WALK
	bcs even			; the walk's first step: lean_there is still of him himself
	cmp #2
	bcs less
	tya
	bpl even
less:	dex
	bra even
:	cmp #.loword(1 - ONE_WALK)
	bcc even
	cmp #.loword(-1)
	bcc more
	tya
	bmi even
more:	inx
even:
	.endif
	txa
	sec
	sbc <lowest
	bpl :+
	ldx <lowest
:	txa
	sec
	sbc <highest
	bmi :+
	ldx <highest
:	stx <lean_x + n
	lda <lean_him + n
	sec
	sbc <view_x + n
	sec
	sbc <lean_x + n
	sta <lean_there + n
.endmacro
; pan_speed: the same as speed_for, but on a walk with a PAN not faster than its part of the walk asks for. In: A = the way, not negative.
; Changes X, Y, lean_pace
pan_speed:
	ldx <lean_pan
	beq speed_for
	stx FACTOR_1			; what is left x its share: / 256
	sta FACTOR_2
	tay
	ldx <lean_pace			; and the product takes 5 cycles
	lda PRODUCT + 2
	cmp #$0080
	bcs :+
	lda PRODUCT + 1
	bra @share_known
:	lda #$7FFF			; more than 16 bits hold: it is far behind
@share_known:
	stx FACTOR_1			; ... x K / 65536, and K has PAN_FINE in it
	sta FACTOR_2
	tya
	jsr speed_for
	sta <lean_pace			; not needed any more
	lda PRODUCT + 2
	.repeat 5
	lsr a
	.endrepeat
	.assert PAN_FINE = 32, error, "pan_speed"
	cmp <lean_pace
	bcc :+
	lda <lean_pace
:	rts
; speed_for: A = the speed for a way of A, 1/256 pixel, not negative: the fastest that still comes to rest there. Changes X.
speed_for:
	.repeat 6
	lsr a
	.endrepeat
	and #$FFFE
	cmp #2 * CELLS
	bcc :+
	lda #2 * CELLS - 2
:	tax
	lda f:lean_speeds,x
	rts

; ---------------------------------------------------------------- the step

; look_ahead: where the camera itself is on its way to, and what the original's picture and ours show from there. Out: lean_base, lean_see, lean_edge, lean_stays. D = PLAYER_PAGE. Changes everything.
.macro BASE_OF n, original
	.local base
	lda f:cam_held
	lsr a
	lda <view_x + n
	bcc base
	lda f:far_x_at + 2 * n + 1	; the script's camera goes beside ours
	cmp #$8000
	ror a
base:	sta <lean_base + n
	jsr original
	sta <lean_edge + n
	lda <view_x + n
	sta <lean_see + n
.endmacro
; X = cam_from: the script's camera is on that object
.macro AHEAD_OF_HIM n, size, field, least, most, shows, original
	.local not_left, seen, shown
	lda f:RECORDS + field + 1,x
	cmp #$8000
	ror a
	clc
	adc #.loword(CORNER - (size) / 2)
	sta <lean_edge + n		; he is in the middle there
	tay
	lda f:cam_held
	lsr a
	lda f:hold_x + n
	bcs seen
	tya
	bmi :+
	cmp least
	bcs not_left
:	lda least
not_left:
	cmp <most
	bcc seen
	lda <most
seen:	sta <lean_see + n
	clc
	adc <lean_goal + n
	sec
	sbc <lean_edge + n
	clc
	adc #shows
	cmp #2 * (shows) + 1
	bcc shown
	lda f:cam_held
	bit #LEAVES			; for this script it stands all the same
	bne shown
	stz <lean_stays
shown:	tya
	jsr original
	sta <lean_edge + n
.endmacro
nowhere:
	rts
look_ahead:
	lda #$FFFF
	sta <at_x			; the walls' numbers were where these are now
	stz <lean_stays
	BASE_OF 0, original_x
	BASE_OF 2, original_y
	lda <cam_who
	cmp #1
	bne nowhere
	lda <cam_mode
	beq nowhere			; at once: it is there
	lda <lean_goal
	ora <lean_goal + 2
	sta <lean_stays
	ldx <cam_from
	AHEAD_OF_HIM 0, SCREEN_W, r_x, <cam_least_x, cam_most_x, SHOWS_X, original_x
	AHEAD_OF_HIM 2, SCREEN_H, r_y, #EDGE, cam_most_y, SHOWS_Y, original_y
	rts

; scene_lean: one step of the lean, while cam_cast is not 0. Behind the camera's own step, before a quake. In: view_x, view_y. Out: lean_x, lean_y. D = PLAYER_PAGE, DB = 0. Changes everything.
scene_lean:
	jsr look_ahead
	ldx <cam_cast
	cpx #GOES_HOME
	beq @home
	lda script_mode
	bne @script_runs
	ldx #GOES_HOME
	stx <cam_cast
@home:	lda #NOBODY
	sta <lean_who
	jsr lean_step
	lda <lean_at
	ora <lean_at + 2
	ora <lean_speed
	ora <lean_speed + 2
	bne @done
	stz <cam_cast			; there
@done:	rts
@script_runs:
	lda <game_flags
	and #GAME_CONTROL
	beq :+
	lda #NOBODY			; he has the controls, though his script runs
	sta <lean_who
	bra lean_step
:	jsr whom
	; falls into lean_step

; lean_step: one step of the lean in both directions, towards lean_who, or home when that is nobody. D = PLAYER_PAGE. Changes everything.
lean_step:
	stz <lean_pan
	ldy <lean_who
	bmi :+
	jsr where_he_is
:	LEAN_ONE 0, SPARE_W, SCREEN_W, MARGIN, p_x, original_x
	LEAN_ONE 2, SPARE_H, SCREEN_H, MARGIN_DOWN, p_y, original_y
	lda <lean_who
	sta <lean_kept
	rts

; whom: does each of the script's people walk or speak? And whom of them does the picture follow now?
; In:      X = cam_cast, D = PLAYER_PAGE; lean_base; box_on, box_face = whose face the box shows.
; Out:     lean_who = his number in the entry x 2, negative = nobody; lean_rest; who_at, who_walks, who_speaks, half_way.
; Changes: A, X, Y, rx, ry, bx, by, lean_face, lean_him, lean_half, lean_place, lean_both. DB = that of the lists meanwhile.
people_left	= by
entry		= bx
one_walks	= rx
one_speaks	= ry
whom:
	lda box_on
	beq :+
	lda box_face
	bne :+
	lda #NO_FACE
:	sta <lean_face
	phx
	lda <lean_base
	jsr original_x
	sta <lean_place
	lda <lean_base + 2
	jsr original_y
	sta <lean_both
	plx
	lda f:casts,x
	xba
	and #$00FF
	sta <people_left
	txa
	clc
	adc #CAST_HEAD
	sta <entry
	lda #NOBODY
	sta <one_walks
	sta <one_speaks
	phb
	pea .loword(^who_at * $0101)
	plb
	plb
	ldy #0
@person:
	ldx <entry
	lda f:casts,x			; his place in the room's list
	tax
	lda f:PLACE_RECORDS,x
	and #$00FF
	beq @gone
	xba
	lsr a
	tax
	lda f:RECORDS + r_type,x
	beq @gone
	bpl @lives
@gone:	lda a:.loword(who_walks),y
	and #WAS_SHOWN << 8
	sta a:.loword(who_walks),y
	lda #0
	sta a:.loword(who_speaks),y
	cpy <lean_who
	bne :+
	lda #NOBODY
	sta <lean_who
:	jmp @next
@lives:
	; where is he, and does the original's picture show him? Who was in it and has left it is gone
	lda f:RECORDS + r_x + 1,x
	lsr a				; a room's coordinates are never below 0
	sta <lean_him
	lda f:RECORDS + r_y + 1,x
	cmp #$8000
	ror a
	sta <lean_him + 2
	lda <lean_him
	clc
	adc #CORNER + AWAY
	sec
	sbc <lean_place
	cmp #WHOLE_W + 2 * AWAY
	bcs @outside
	lda <lean_him + 2
	clc
	adc #CORNER + AWAY
	sec
	sbc <lean_both
	cmp #WHOLE_H + 2 * AWAY
	bcs @outside
	lda a:.loword(who_walks),y
	ora #WAS_SHOWN << 8
	sta a:.loword(who_walks),y
	bra @here
@outside:
	lda a:.loword(who_walks),y	; one who comes in is welcome
	and #WAS_SHOWN << 8
	beq @here
	jmp @gone
@here:
	; has he set out on his walk with a PAN, or come to its end?
	phx
	ldx <entry
	lda f:casts + 5,x		; his PAN
	and #$00FF
	beq @no_pan
	tax
	lda <lean_him
	sec
	sbc f:pans - PAN_SIZE,x
	clc
	adc #CORNER + PAN_NEAR
	cmp #2 * PAN_NEAR + 1
	bcs :+
	lda a:.loword(who_walks),y
	ora #SETS_OUT << 8
	bra @sets
:	lda <lean_him
	sec
	sbc f:pans - PAN_SIZE + 2,x
	clc
	adc #CORNER + PAN_NEAR
	cmp #2 * PAN_NEAR + 1
	bcs @no_pan
	lda a:.loword(who_walks),y
	and #.loword(~(SETS_OUT << 8))
@sets:	sta a:.loword(who_walks),y
@no_pan:
	plx
	; He walks when he has turned round or is STIR pixels from where he rested, and for T_ACTIVE steps more. All of it in bytes: his low ones are enough
	sep #$20
	.a8
	lda f:RECORDS + r_dir,x
	sta <lean_half			; where he looks
	lda a:.loword(who_walks + 1),y
	bpl @comes			; IS_THERE
	lda <lean_half
	cmp a:.loword(who_speaks + 1),y
	beq :+
	sta a:.loword(who_speaks + 1),y
	lda #T_ACTIVE
	sta a:.loword(who_walks),y
:	lda <lean_him
	clc
	adc #STIR - 1
	sec
	sbc a:.loword(who_at),y
	cmp #2 * STIR - 1
	bcs @stirs
	lda <lean_him + 2
	clc
	adc #STIR - 1
	sec
	sbc a:.loword(who_at + 1),y
	cmp #2 * STIR - 1
	bcs @stirs
	lda a:.loword(who_walks),y
	beq @speaks
	dec a
	bra @walks
@comes:
	; he was not there in the step before: he rests where he is now
	ora #IS_THERE
	sta a:.loword(who_walks + 1),y
	lda <lean_half
	sta a:.loword(who_speaks + 1),y
	ldx <entry
	lda f:casts + 3,x
	cmp #BETWEEN
	beq @between
	lda #0
	bra @rests
@between:
	rep #$20
	.a16
	lda <p_x + 1
	lsr a
	eor #$FFFF
	sec
	adc <lean_him
	cmp #$8000
	ror a
	sta a:.loword(half_way)		; and the picture has him from now on, as if he walked
	sep #$20
	.a8
@stirs:	lda #T_ACTIVE
@rests:	xba
	lda <lean_him
	sta a:.loword(who_at),y
	lda <lean_him + 2
	sta a:.loword(who_at + 1),y
	xba
@walks:	sta a:.loword(who_walks),y
@speaks:
	ldx <entry
	lda f:casts + 2,x		; his face
	beq @silent
	cmp <lean_face
	bne @silent
	lda a:.loword(who_speaks),y
	cmp #T_SPEAKS
	bcs :+
	inc a
	sta a:.loword(who_speaks),y
:	rep #$20
	.a16
	bit <one_speaks			; the first of them
	bpl @moves
	sty <one_speaks
	bra @moves
	.a8
@silent:
	lda #0
	sta a:.loword(who_speaks),y
	rep #$20
	.a16
@moves:	lda a:.loword(who_walks),y
	and #$00FF
	beq @next
	bit <one_walks
	bpl @next
	sty <one_walks
@next:	lda <entry
	clc
	adc #WHO_SIZE
	sta <entry
	iny
	iny
	dec <people_left
	beq :+
	jmp @person

	; Who walks comes before who speaks, and who has the picture keeps it
:	ldy <lean_who
	bmi @nobody
	lda a:.loword(who_walks),y
	and #$00FF
	bne @same
	ldx <one_walks
	bpl @take
	lda a:.loword(who_speaks),y
	and #$00FF
	bne @same
	ldy <one_speaks
	bmi @quiet
	lda <lean_rest
	cmp #T_PAUSE
	bcs @takes
	lda a:.loword(who_speaks),y
	and #$00FF
	cmp #T_SPEAKS
	bcs @takes
	bra @chosen			; not yet
@quiet:	lda <lean_rest
	inc a
	sta <lean_rest
	cmp #T_REST
	bcc @chosen
	lda #T_REST
	sta <lean_rest
	lda <lean_stays
	bne @chosen			; home is the script's camera then, and whom that is on the picture shows already
	lda #NOBODY
	sta <lean_who
	bra @chosen
@nobody:
	ldx <one_walks
	bpl @take
	ldy <one_speaks
	bpl @takes
	bra @chosen
@take:	txy
@takes:	sty <lean_who
@same:	stz <lean_rest
@chosen:
	plb
	rts

; where_he_is: lean_him and lean_half = the middle, pixels of the room as view_x counts, and half the size of the one with number Y / 2.
; On a walk with a PAN his x is that of its end, and lean_pan and lean_pace say how fast the picture goes there.
; In:      Y = lean_who, D = PLAYER_PAGE. Changes A, X, Y.
where_he_is:
	tya
	.assert WHO_SIZE = 6, error, "where_he_is"
	asl a				; Y is 2 for each: x 3
	sty <lean_him
	clc
	adc <lean_him
	adc <cam_cast
	adc #CAST_HEAD
	tay
	tax
	lda f:casts + 3,x
	and #$00FF
	sta <lean_half
	lda f:casts + 4,x
	and #$00FF
	sta <lean_half + 2
	lda f:casts + 5,x
	and #$00FF
	sta <lean_pan
	lda f:casts,x
	tax
	lda f:PLACE_RECORDS,x
	and #$00FF
	xba
	lsr a
	tax
	.repeat 2, N
	lda f:RECORDS + r_x + 1 + 4 * N,x
	cmp #$8000
	ror a
	clc
	adc #CORNER
	sta <lean_him + 2 * N
	.endrepeat
	ldx <lean_pan
	bne pans_there
	lda <lean_half
	cmp #BETWEEN
	bne @done
	lda <look_x + 1			; the camera itself is on its way to so many pixels before Quote, and brings its own share of the way: so the picture comes to rest there once, and does not go too far and back
	and #$00FF
	eor #$0080
	sec
	sbc #$0080
	eor #$FFFF
	sec
	adc f:half_way
	clc
	adc <view_x
	clc
	adc #SCREEN_W / 2
	sta <lean_him
@done:	rts
; X: his PAN. He is on that walk when he has set out, is PAN_NEAR pixels and more from its beginning and not behind its end: the product is below 0, or too high, everywhere else
pans_there:
	stz <lean_pan
	phx
	ldx <lean_who
	lda f:who_walks,x
	plx
	and #SETS_OUT << 8
	beq @rests
	lda f:pans - PAN_SIZE + 4,x
	sta FACTOR_1
	lda <lean_him
	sec
	sbc f:pans - PAN_SIZE,x
	clc
	adc #PAN_NEAR
	cmp #2 * PAN_NEAR + 1
	bcc @rests			; still at its beginning
	sbc #PAN_NEAR
	asl a				; two for each pixel: 64 at the end
	sta FACTOR_2
	lda f:pans - PAN_SIZE + 4,x	; the product takes 5 cycles
	bpl :+
	eor #$FFFF
	inc a
:	sta <lean_pace
	lda PRODUCT + 2
	cmp #PAN_CELLS
	bcs @rests
	asl a
	tay
	lda f:pans - PAN_SIZE + 2,x
	sta <lean_him
	tyx
	lda f:pan_shares,x
	sta <lean_pan
@rests:	rts
