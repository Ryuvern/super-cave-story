; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The camera, Quote's picture and where he is drawn. Last of all in a step. 0x40EE70, 0x414BF0.
; SA-1, A and X 16 bits, DB = 0. step_view is entered with D = 0, what scripts and rooms call with any D; all others here run with D = PLAYER_PAGE.
; A, X and Y are lost unless a line says otherwise.
; The camera counts in 1/512 pixel of the room, whatever UNIT is; its place is the left and upper edge of the screen.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.include "original.inc"
.import fade_state : abs, box_on : abs, box_high : abs
.global picture, view_inside, place_exactly, him_shares
.global scene_lean, hold_asks, hold_ends, still_there
.segment "BWREST2" : far
cam_held:	.res 2		; HOLDS, LEAVES, STILL, WAITS, ASKED. Without HOLDS the script's camera is the picture's
hold_x:		.res 2		; there the picture stands, pixels as view_x
hold_y:		.res 2
hold_with:	.res 2		; until the step decides: whom the camera leaves, a record's offset, or WITH_HIM or WITH_NOBODY
far_x_at:	.res 4		; the script's own camera while the picture is held, as cam_x_at
far_y_at:	.res 4
stood_px:	.res 2		; the lower words of p_x and of cam_x_at in the last picture for which x_goes was asked
stood_cam:	.res 2
.if STEPS <> 50
; Whom he stands on, or who holds him from the side: the contact notes it in each step (src/engine/after.s, src/bosses/contact.s), ride_shown (src/join/ride.s) draws him beside it
ride_x:		.res 2		; a handle, 0 = nobody
ride_y:		.res 2
ride_last:	.res 2		; ride_x of the picture before, once more: who runs against something is held by it in every second step only
seen_view:	.res 2		; the picture's first pixel across and the lower word of cam_x_at in the last picture: x_back
seen_cam:	.res 2
.endif
.segment "ENGINE"

CENTRE		= 8			; from the coordinate of a tile, its middle, to its corner
FRAME_AWAY	= 11
SCRIPT_DEATH	= 40
JUMP_PIXELS	= 12			; further than this from one picture to the next is a new place, not a movement
; He moves on the screen when he is this far from his place, 1/512 pixel. In the air less, so that a jump stays an even curve
STEADY_REACH	= 384
STEADY_AIR	= 320
SLOPE_PICTURES	= 8			; how long one step up or down on the ground counts as a slope
SETTLE		= 53			; the fine adjustment for each step, 1/512 pixel
HOLD_MARGIN	= 12			; so far from the screen's edges his middle stays while the camera follows somebody else and the player moves him

.if UNIT <> 512
.error "The camera needs its places in 1/512 pixel: shift p_x and p_y by one for UNIT = 1024"
.endif

; TARGET to, player, look, record, half: the point that the camera wants at its corner, 4 bytes.
; In: A = cam_who, X = cam_from
.macro TARGET to, player, look, field, half
	.local object, point, plus, have, made, offset
	offset = (CENTRE - (half)) * PIXEL
	cmp #1
	beq object
	bcs point
	.if CAMERA_AFTER
	ldx #.hiword(offset)
	lda look
	asl a				; from 1/256 pixel; C = its sign
	bcc plus
	dex
plus:	clc
	adc player
	sta to
	txa
	adc player + 2
	tax
	lda to
	clc
	adc #.loword(offset)
	sta to
	bcc have
	inx
have:	stx to + 2
	bra made
	.else
	lda player			; made before he moved
	clc
	adc #.loword(offset)
	sta to
	lda player + 2
	adc #.hiword(offset)
	sta to + 2
	bra made
	.endif
object:	lda f:RECORDS + field,x
	clc
	adc #.loword(offset)
	sta to
	lda f:RECORDS + field + 2,x
	adc #.hiword(offset)
	sta to + 2
	bra made
point:	lda f:$400000 + (field - r_x),x
	clc
	adc #.loword(offset)
	sta to
	lda f:$400002 + (field - r_x),x
	adc #.hiword(offset)
	sta to + 2
made:
.endmacro
.assert r_y = r_x + 4, error, "TARGET takes a point as x and y behind each other"

.if CAMERA_AFTER
; FOLLOW at, to: the camera goes a share of the way. The share is that of 5/6 of the original's step: 1 - (1 - 1/divisor)^(5/6).
.macro FOLLOW at, to
	.local far, near, moved, all, done
	ldx <cam_mode
	beq all				; at once
	lda to				; distance
	sec
	sbc at
	sta to
	lda to + 2
	sbc at + 2
	sta to + 2
	clc
	adc #4
	cmp #8
	bcs far				; more than 512 pixels
	lda f:camera_shares,x
	sta FACTOR_1
	lda to				; distance / 8, rounded down, x share / 65536
	.repeat 3
	lsr to + 2
	ror a
	.endrepeat
	sta FACTOR_2
	nop
	lda at				; the product takes 5 cycles
	clc
	adc PRODUCT + 2
	bra moved
far:	jsr go_far
	lda <bx
	clc
	adc at
	sta at
	lda <by
	adc at + 2
	sta at + 2
	bra done
moved:	sta at
	lda #0
	bit PRODUCT + 2
	bpl near
	dec a
near:	adc at + 2
	sta at + 2
	bra done
all:	lda to
	sta at
	lda to + 2
	sta at + 2
done:
.endmacro

; go_far: a share of a long way, 32 bits: more than 512 pixels, at a door or behind an object.
; In:      rx, ry = the way, 1/512 pixel; X = cam_mode.
; Out:     bx, by = the share of it, the same unit, in steps of 1/32 pixel.
; Changes: A.
go_far:
	lda f:camera_shares,x
	sta FACTOR_1
	lda <rx				; distance / 128
	asl a
	lda <rx + 1
	rol a
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	sta <bx
	stz <by
	cmp #$8000
	bcc :+
	dec <by
:	.repeat 4
	asl <bx
	rol <by
	.endrepeat
	rts

.else
; The original's: distance / divisor, rounded towards 0
.macro FOLLOW at, to
	lda to
	sec
	sbc at
	sta to
	lda to + 2
	sbc at + 2
	sta to + 2
	ldx <cam_mode
	jsr shared_by
	lda to
	clc
	adc at
	sta at
	lda to + 2
	adc at + 2
	sta at + 2
.endmacro
; shared_by: rx, ry (32 bits) / divisor X: 0 = 1, 2 = 16, 4 = 32, 6 = 64. Changes A, Y
shared_by:
	cpx #0
	beq @done
	lda <ry
	bpl :+
	lda f:one_less,x		; so that the shifts round towards 0
	clc
	adc <rx
	sta <rx
	bcc :+
	inc <ry
:	lda f:halvings,x
	tay
:	lda <ry
	cmp #$8000
	ror <ry
	ror <rx
	dey
	bne :-
@done:	rts
.endif

; PIXELS: A = the whole pixel of a place in 1/512 pixel, 4 bytes
.macro PIXELS from
	lda from + 1
	cmp #$8000
	ror a
.endmacro

; ---------------------------------------------------------------- where he is drawn
; He and the camera move at nearly the same speed, but reach the next whole pixel at slightly different moments; drawn exactly, he would jump
; one pixel to and fro. So he keeps his place on the screen, steady_x and steady_y, until he is really somewhere else. In a direction in which
; he stands he is drawn exactly, because then he may touch a wall or the floor. To run against a wall is to stand, whatever his speed says: held there he
; would go a pixel to and fro in front of it, for as long as the camera comes after him. And while the camera still goes the other way (he has turned round)
; he would shake against the ground if he were held: GOES_ON_SCREEN. On something that carries him, and beside something that pushes
; him, all of this is only where he begins: ride_shown (src/join/ride.s) puts him beside the picture of that thing.

; EXACT_PLACE drawn, view, steady, steady_f: A = his exact pixel in the room
.macro EXACT_PLACE drawn, view, steady, steady_f
	sta drawn
	.if CAMERA_AFTER
	sec
	sbc view
	sta steady
	xba				; x 512, the low word
	and #$FF00
	asl a
	sta steady_f
	.endif
.endmacro
.if CAMERA_AFTER
; HOLD_STEADY moving, place, drawn, view, steady, steady_f, reach. In: A = his place on the screen, 1/512 pixel, low word. moving: a word that is
; 0 when he stands in this direction, or nothing: he moves.
.macro HOLD_STEADY moving, place, drawn, view, steady, steady_f, reach
	.local exact, keep, further, done
	.ifnblank moving
	ldx moving
	beq exact
	.endif
	sec
	sbc steady_f
	tay				; how far he is from where he is drawn
	bpl further
	eor #$FFFF
	inc a
further:
	cmp reach
	bcc keep
	cmp #JUMP_PIXELS * PIXEL
	bcs exact			; that is no movement
	tya
	clc
	adc #PIXEL / 2			; to the nearest pixel
	and #.loword(-PIXEL)
	tay
	clc
	adc steady_f
	sta steady_f
	tya
	xba
	and #$00FF
	lsr a
	eor #$0040
	sec
	sbc #$0040
	clc
	adc steady
	sta steady
keep:	lda view
	clc
	adc steady
	sta drawn
	PIXELS place			; his place was compared by its lower word alone: a script that moves him by 128 pixels on the screen, or twice as far, is seen here
	sec
	sbc drawn
	clc
	adc #JUMP_PIXELS
	cmp #2 * JUMP_PIXELS + 1
	bcc done
exact:	PIXELS place
	EXACT_PLACE drawn, view, steady, steady_f
done:
.endmacro
AT_A_WALL	= $4001			; p_touch: left or right of him
; GOES_ON_SCREEN moves: what HOLD_STEADY asks sideways. moves = 0: exactly: he stands or runs against a wall, or the camera goes against him: both ways are even ones then.
; Else he moves and may be held. Keeps A, in bx. 50 to 70 cycles
.macro GOES_ON_SCREEN moves
	.local done
	sta <bx
	stz moves
	lda <cam_x_at
	sec
	sbc f:stood_cam
	tax				; the camera's way
	lda <cam_x_at
	sta f:stood_cam
	lda <p_x
	sec
	sbc f:stood_px			; his own
	tay
	lda <p_x
	sta f:stood_px
	lda <q_xs			; 0: he stands, or something carries him
	beq done
	sta moves
	tya
	bne :+
	lda <p_touch
	and #AT_A_WALL
	beq done			; he only begins: the next step takes him on
	stz moves
	bra done
:	sty moves
	txa
	beq done			; the camera stands
	eor moves
	bpl done
	stz moves
done:	lda <bx
.endmacro
.endif

; ---------------------------------------------------------------- step_view

.if CAMERA_AFTER
; FOLLOW_HIM at, player, look, middle, far: the usual way, with 16 bits: the camera goes its share of the way to him. `middle`: pixels from
; the screen's left edge to where he should be. FACTOR_1 = the share. The distance is (player - at) / 2 + look - middle, in 1/256
; pixel; goes to `far` when it does not fit: sideways from 248 pixels on, down the screen from 232 on.
.macro FOLLOW_HIM at, player, look, middle, far
	.local back, done
	lda player
	sec
	sbc at
	tay
	lda player + 2
	sbc at + 2
	lsr a
	bne far				; not within 256 pixels right of the camera
	tya
	ror a
	cmp #((middle) + 128) * 256	; from here on the signed number below would turn round, and the camera go away from him
	bcs far
	sbc #(middle) * 256 - 1		; C = 0
	clc
	adc look
	bvs far
	sta FACTOR_2
	nop				; the product takes 5 cycles
	lda PRODUCT + 2
	bmi back
	clc
	adc at
	sta at
	bcc done
	inc at + 2
	bra done
back:	clc
	adc at
	sta at
	bcs done
	dec at + 2
done:
.endmacro

; step_view: the last of Quote's part in a step, behind objects, shots and effects. The camera goes after him or whom a script names; then it is
; known which pixel of the room the screen begins with, where on the screen he is drawn, how far the picture leans or shakes, and which picture of
; him is shown.
; In:      D = 0.
; Out:     D = 0. view_x, view_y; draw_x, draw_y, p_frame, p_shown, hud_hurt, p_on_floor.
; Changes: A, X, Y, the walls' words (at_x, at_test to by), and random numbers in a quake. At 60 steps x_far and y_far, the long ways, stand where a
; branch reaches them.
x_far:	jsr follow_x_far
	jmp x_followed
step_view:
	lda #PLAYER_PAGE
	tcd
	lda <cam_share
	bne :+
	jmp follow_other		; something else than him, or at once
:	sta FACTOR_1
	FOLLOW_HIM cam_x_at, p_x, look_x, SCREEN_W / 2 - CENTRE, x_far
x_followed:
	FOLLOW_HIM cam_y_at, p_y, look_y, SCREEN_H / 2 - CENTRE, y_far
followed:

	; ---- Sideways: the camera inside of the room, the pixel that the screen begins with, and he on it.
	; The screen shows the camera with a fine adjustment, cam_phase, which brings the camera's fraction of a pixel in line with his, a
	; little in each step. Both then change their pixel at the same moment, and he does not shake against the screen while he walks
	lda <cam_x_at + 1
	bmi x_low
	lsr a
	cmp <cam_least_x
	bcc x_low
	cmp <cam_most_x
	bcs x_high
	tax				; the camera's pixel
	lda <p_x
	sec
	sbc <cam_x_at
	tay				; how far he is from it, low word
	and #511
	cmp <cam_phase
	bne x_settles
	; In line. As long as he keeps his place on the screen, he and the picture go on together
	tya
	sbc <cam_phase			; C = 1
	cmp <steady_fx
	bne x_uneven
	PIXELS p_x
	sta <draw_x
	sec
	sbc <steady_x
	sta <view_x
	.if STEPS <> 50
	cmp f:seen_view
	beq :+
	jsr x_back
	bcs x_on_screen_far
:	.endif
	jmp x_done
	.if STEPS <> 50
x_on_screen_far:
	jmp x_on_screen
	.endif
y_far:	jsr follow_y_far
	jmp followed
x_low:	; at an edge the camera stands on a whole pixel
	lda <cam_least_x + 2
	sta <cam_x_at
	lda <cam_least_x + 4
	sta <cam_x_at + 2
	lda <cam_least_x
	bra x_edge
x_high:	lda <cam_most_x + 2
	sta <cam_x_at
	lda <cam_most_x + 4
	sta <cam_x_at + 2
	lda <cam_most_x
x_edge:	sta <view_x
	stz <cam_phase
	lda <p_x
	sec
	sbc <cam_x_at
	bra x_on_screen
x_uneven:
	lda <cam_phase
	sta <bx
	bra x_view
x_settles:	; A = the fraction that the phase should have, C = more than now. This picture still shows the old one
	sta <by
	lda <cam_phase
	sta <bx
	bcc :+
	adc #SETTLE - 1			; C = 1
	cmp <by
	bcc x_phase_known
	lda <by
	bra x_phase_known
:	sbc #SETTLE - 1			; C = 0
	bmi x_wanted
	cmp <by
	bcs x_phase_known
x_wanted:
	lda <by
x_phase_known:
	sta <cam_phase
x_view:	; view_x = the pixel of camera + phase
	stx <view_x
	lda <cam_x_at
	and #511
	clc
	adc <bx
	cmp #512
	bcc :+
	inc <view_x
:	.if STEPS <> 50
	lda <view_x
	cmp f:seen_view
	beq :+
	jsr x_back
	bcs x_on_screen
:	.endif
	tya				; and he from there
	sec
	sbc <bx
x_on_screen:
	GOES_ON_SCREEN <by
	HOLD_STEADY <by, p_x, draw_x, view_x, steady_x, steady_fx, #STEADY_REACH
x_done:
	.if STEPS <> 50
	lda <view_x
	sta f:seen_view
	lda <cam_x_at
	sta f:seen_cam
	.endif

	; ---- Up and down: the same without a phase
	lda <cam_y_at + 1
	bmi y_low
	lsr a
	cmp #EDGE
	bcc y_low
	cmp <cam_most_y
	bcc y_inside
	lda <cam_most_y + 2
	sta <cam_y_at
	lda <cam_most_y + 4
	sta <cam_y_at + 2
	lda <cam_most_y
	bra y_inside
y_low:	lda #EDGE * PIXEL
	sta <cam_y_at
	stz <cam_y_at + 2
	lda #EDGE
y_inside:
	sta <view_y
	; Does he move? On a slope the ground sets his height, and his speed down is 0: there his changing height shows it
	PIXELS p_y
	tax
	lda <q_ys
	bne y_air
	ldy <slope_ys
	stz <slope_ys
	cpx <slope_py
	beq y_level
	stx <slope_py
	cpy #0				; not when he lands: his feet belong on the floor at once
	bne y_level
	lda #SLOPE_PICTURES
	sta <slope_time
	bra y_slope
y_level:
	lda <slope_time
	beq y_exact
	dec <slope_time
	beq y_exact
y_slope:
	lda <p_y			; at the end of the slope, or where he stops: exactly, or he goes a pixel up and down while the camera comes after him
	cmp <carried_py
	beq y_exact
	sta <carried_py
	ldy #STEADY_REACH
	bra y_steady
y_exact:
	txa
	EXACT_PLACE draw_y, view_y, steady_y, steady_fy
	jmp y_done			; too far for a branch
y_air:	sta <slope_ys
	stx <slope_py
	lda <slope_time
	beq :+
	dec <slope_time
:	ldy #STEADY_AIR
	bit <p_touch
	bpl y_steady
	; He touches the floor (he lands, or something carries him: then ride_shown has the last word) and goes as the drawing shows a thing (HELD in src/sprites/loop.inc), to the same pixel in the same frame: it stands
	; = exactly; it moves = where he was, until he is 3/4 pixel away, and then of the two pixels that are near enough the upper one
	lda <p_y
	cmp <carried_py
	beq y_exact
	sta <carried_py
	sec
	sbc <cam_y_at
	sec
	sbc <steady_fy
	tay
	bpl :+
	eor #$FFFF
:	cmp #STEADY_REACH
	bcc @stays
	cmp #JUMP_PIXELS * PIXEL
	bcs y_exact
	tya
	clc
	adc #PIXEL / 4
	and #.loword(-PIXEL)
	tay
	clc
	adc <steady_fy
	sta <steady_fy
	tya
	xba
	and #$00FF
	lsr a
	eor #$0040
	sec
	sbc #$0040
	clc
	adc <steady_y
	sta <steady_y
@stays:	lda <view_y
	clc
	adc <steady_y
	sta <draw_y
	jmp y_done
y_steady:
	sty <by
	lda <p_y
	sec
	sbc <cam_y_at
	HOLD_STEADY , p_y, draw_y, view_y, steady_y, steady_fy, by
y_done:
	lda <quake_weak
	ora <quake_strong
	.if STEPS <> 50
	ora <quake_seen_x
	ora <quake_seen_y
	.endif
	ora <cam_cast
	beq :+
	jsr moved_picture
:	jsr picture
	lda #0
	tcd
	rts

	.if STEPS <> 50
; x_back: the picture has just gone on by a pixel. It never goes against the camera's own way, and not by itself while the camera stands: the fine adjustment, which settles by a tenth of a pixel
; in each picture, would do that to it and take it back again when the camera goes slower than that, whenever it comes to rest. Then the picture stays, and all that is drawn counts from the edge of its
; pixel (as scan_camera, src/join/draw.s). The adjustment itself goes on as it was. Carry clear: it may go. Carry set: view_x is the old one, A = his place on the screen, 1/512 pixel. Keeps Y, bx when carry is clear.
x_back:
	lda <cam_x_at
	sec
	sbc f:seen_cam
	tax
	lda <view_x
	sec
	sbc f:seen_view
	dec a
	beq @right
	inc a
	inc a
	bne @goes
	txa
	bmi @goes
	lda #0				; the left edge of the old pixel
	bra @stays
@right:	txa
	beq :+
	bpl @goes
:	lda #PIXEL - 1			; its right edge
@stays:	sta <bx
	lda f:seen_view
	sta <view_x
	xba
	and #$FF00
	asl a
	clc
	adc <bx
	sta <bx
	lda <p_x
	sec
	sbc <bx
	sec
	rts
@goes:	clc
	rts
	.endif

; follow_other: the camera follows an object or a point, or is on him at once. follow_x_far, follow_y_far: it has a long way to him.
follow_other:
	lda <cam_who
	cmp #CAMERA_STANDS
	bne :+
	jmp followed
:	lda f:cam_held
	beq :+
	jsr held_step
	bcs @followed
:	jsr follow_x_far
	jsr follow_y_far
@followed:
	jmp followed
; wants_x, wants_y: rx = where the camera wants its corner; camera_x, camera_y: it goes its share of the way there
follow_x_far:
	; leaves FACTOR_1 as step_view needs it behind this
	jsr wants_x
camera_x:
	FOLLOW cam_x_at, rx
	lda <cam_share
	sta FACTOR_1
	rts
follow_y_far:
	jsr wants_y
camera_y:
	FOLLOW cam_y_at, rx
	rts

.else
; step_view at 50 steps, the original's: the same without the steady drawing and without the short ways
step_view:
	lda #PLAYER_PAGE
	tcd
	lda <cam_who
	cmp #CAMERA_STANDS
	beq stands
	lda f:cam_held
	beq :+
	jsr held_step
	bcs stands
:	jsr follow_x_far
	jsr follow_y_far
stands:
	jsr inside
	jsr place_exactly
	lda <quake_weak
	ora <quake_strong
	.if STEPS <> 50
	ora <quake_seen_x
	ora <quake_seen_y
	.endif
	ora <cam_cast
	beq :+
	jsr moved_picture
:	jsr picture
	lda #0
	tcd
	rts
follow_x_far:
	jsr wants_x
camera_x:
	FOLLOW cam_x_at, rx
	rts
follow_y_far:
	jsr wants_y
camera_y:
	FOLLOW cam_y_at, rx
	rts
.endif

; ---------------------------------------------------------------- held: a script turns its camera to somebody whom the picture shows already, or nearly
; The picture stands then. When he is not in it, or too near to its edge, it goes only as far as he needs, if whoever the camera leaves stays in it, too.
; The script's own camera goes on beside it (far_x_at, far_y_at), so that the original's picture is known. When it ends the picture's camera is the script's again, from where it stands: it goes
; to its goal in the script's own way.
; cam_held: its bits stand in original.inc. ASKED = a script has just turned the camera to somebody else; the next step decides, when he stands where that step puts him; hold_x, hold_y is where the camera was on its way to
WITH_NOBODY	= $FFFF
WITH_HIM	= $FFFE			; Quote
SLACK_X		= 16			; he may come so much nearer to the edge than the margin before the script's camera goes with him: nobody lets it go by trembling or by swinging back before he runs
SLACK_Y		= 8
AMPLE		= 4			; when the picture has to move for him it goes so much further: the table of the lean has some people wider than HALF_HIS
BOX_LINE	= 152			; whom the box at the bottom would hide: his middle is lower in the picture than this

.if CAMERA_AFTER
HIS_X		= p_x
HIS_Y		= p_y
.else
HIS_X		= follow_x
HIS_Y		= follow_y
.endif
wants_x:
	ldx <cam_from
	lda <cam_who
	TARGET rx, HIS_X, look_x, r_x, SCREEN_W / 2
	jmp keep_x
wants_y:
	ldx <cam_from
	lda <cam_who
	TARGET rx, HIS_Y, look_y, r_y, SCREEN_H / 2
	jmp keep_y

; RESTS to, least, most: `to` = the place that rx wants, inside of the room, whole pixels
.macro RESTS to, least, most
	.local low, high, done
	PIXELS rx
	bmi low
	cmp least
	bcs high
low:	lda least
high:	cmp <most
	bcc done
	lda <most
done:	sta to
.endmacro
; rests: hold_x, hold_y = where the script's camera comes to rest. D = PLAYER_PAGE. Changes everything.
rests:	jsr wants_x
	RESTS f:hold_x, <cam_least_x, cam_most_x
	jsr wants_y
	RESTS f:hold_y, #EDGE, cam_most_y
	rts

; hold_asks: a script turns the camera to the object X. Before cam_who, cam_from and cam_mode change. DB = 0, any D. Keeps X; changes A, Y.
hold_asks:
	lda f:cam_held
	bit #STILL
	bne @done
	lda cam_who
	cmp #1
	bne :+
	cpx cam_from
	beq @done			; it is on him already
:	phx
	phd
	lda #PLAYER_PAGE
	tcd
	jsr turns_away
	lda f:cam_held
	bmi @asked			; two commands in one step
	ldx #WITH_HIM
	lda <cam_who
	beq :+
	ldx <cam_from
	cmp #1
	beq :+
	ldx #WITH_NOBODY
:	txa
	sta f:hold_with
	lda <cam_who
	cmp #CAMERA_STANDS
	beq @asked
	lda f:cam_held
	lsr a
	bcs :+				; it stands there
	jsr rests
:	lda f:cam_held
	and #HOLDS | LEAVES
	ora #ASKED
	sta f:cam_held
@asked:
	pld
	plx
@done:	rts

; hold_ends: a script turns the camera to Quote or to a boss. DB = 0, any D. Keeps X; changes A, Y.
hold_ends:
	lda f:cam_held
	bit #STILL
	bne :+
	phd
	lda #PLAYER_PAGE
	tcd
	jsr goes_on
	jsr turns_away
	pld
:	rts

; goes_on: the picture is held no more: the script's camera is there where it stands now, with its lean, and goes on from there. D = PLAYER_PAGE.
; Out: A = cam_held, of which only LEAVES may be left. Changes Y.
.macro GOES_ON n
	ldy <lean_x + n
	beq :+
	tya
	eor #$FFFF
	inc a
	pha
	clc
	adc <lean_goal + n
	sta <lean_goal + n
	pla
	xba
	and #$FF00
	clc
	adc <lean_at + n
	sta <lean_at + n
	stz <lean_x + n
	tya				; x 512
	clc
	adc <cam_x_at + 2 * n + 1	; twice, 1/256 pixel each
	sta <cam_x_at + 2 * n + 1
	tya
	clc
	adc <cam_x_at + 2 * n + 1
	sta <cam_x_at + 2 * n + 1
:
.endmacro
goes_on:
	lda f:cam_held
	lsr a
	bcc @done
	GOES_ON 0
	GOES_ON 2
@done:	lda f:cam_held
	and #LEAVES			; that is the script's
	sta f:cam_held
	rts

; turns_away: the lean was only held for him whom the camera leaves (lean.s): it goes home. Changes A.
turns_away:
	lda <lean_rest
	cmp #T_REST
	bcc :+
	lda #NOBODY
	sta <lean_who
:	rts

; HIS_MIDDLE to, field: the middle of the one in the record X, pixels of the room as view_x counts
.macro HIS_MIDDLE to, field
	lda f:RECORDS + field + 1,x
	cmp #$8000
	ror a
	clc
	adc #CORNER
	sta <to
.endmacro
; SEEN him, place, size, near: C = 0: a picture of that size that begins at `place` shows him, his middle `near` pixels from its edge at least
.macro SEEN him, place, size, near
	lda <him
	sec
	sbc place
	sec
	sbc #near
	cmp #(size) - 2 * (near) + 1
.endmacro
; NEAREST him, at, to, size, near: `to` = `at` when that shows him so, or else the nearest place that does, and AMPLE pixels more
.macro NEAREST him, at, to, size, near
	.local done
	lda <him
	sec
	sbc #(near) + AMPLE
	sta <to
	sec
	sbc <at
	cmp #.loword(-AMPLE)
	bmi done			; he is left of it
	lda <him
	sec
	sbc #(size) - (near) - AMPLE
	sta <to
	sec
	sbc <at
	sec
	sbc #AMPLE + 1
	bpl done
	lda <at
	sta <to
done:
.endmacro
; INSIDE at, least, most: a place inside of the room. Out: A = it
.macro INSIDE at, least, most
	.local low, high, done
	lda <at
	bmi low
	cmp least
	bcs high
low:	lda least
high:	cmp <most
	bcc done
	lda <most
done:	sta <at
.endmacro
NEAR_X		= MARGIN + HALF_HIS
NEAR_Y		= MARGIN_DOWN + HALF_HIS
him_x		= rx			; the one that the script's camera is on
him_y		= ry
stood_x		= bx			; the picture with its lean, where it was on its way to
stood_y		= by
goes_x		= lean_place		; ... and where he needs it
goes_y		= lean_both
with_x		= lean_him		; whom the camera has left
with_y		= lean_him + 2

; held_step: the camera's step while cam_held is not 0. Its ways out stand in front of it.
; Out:     carry clear = it is the script's camera as always, and still has to go; carry set = both cameras have gone, the picture's and the
;          script's beside it.
; Changes: everything but D = PLAYER_PAGE.
not_held:
	; The picture is held no more. One that stood still for a whole script hands over to Quote softly, any other goes on from where it stands
	lda f:cam_held
	and #STILL
	beq @goes_on
	lda <cam_who
	bne @goes_on
	.if STEPS = 60
	ldx <cam_mode			; and with Quote in the usual way again
	lda f:him_shares,x
	sta <cam_share
	.endif
	lda f:cam_held
	lsr a
	bcc @goes_on
	jsr hands_back
	lda f:cam_held
	and #LEAVES
	sta f:cam_held
	bra its_own
@goes_on:
	jsr goes_on
its_own:
	clc
	rts
he_is_free:
	; The player moves him again: nothing is held any longer
	lda f:cam_held
	lsr a
	bcs not_held
	bit #STILL / 2
	beq not_held
	bra its_own			; the script that brings the picture has only just begun
held_step:
	lda <game_flags
	and #GAME_CONTROL
	bne he_is_free
	lda f:cam_held
	bit #STILL
	beq @not_still
	lsr a
	bcc :+
	jmp holds
:	lda f:hold_x			; the script began in the room: it goes there softly from where it is
	pha
	jsr rests
	pla
	sta f:hold_x
	jmp begins
@not_still:
	bit #HOLDS | ASKED | WAITS
	beq its_own
	lda <cam_mode
	beq not_held			; at once
	ldx <cam_from
	HIS_MIDDLE him_x, r_x
	HIS_MIDDLE him_y, r_y
	lda f:hold_x
	clc
	adc <lean_goal
	sta <stood_x
	lda f:hold_y
	clc
	adc <lean_goal + 2
	sta <stood_y
	lda f:cam_held
	bpl :+
	jmp asked
:	lsr a
	bcs @stands
	jsr a_mark
	bcs its_own
	jsr rests			; the script has put somebody at the place that it showed: from here on he is seen
	jmp begins
@stands:
	bit #(LEAVES | TIGHT) / 2
	bne @box
	SEEN him_x, <stood_x, SCREEN_W, NEAR_X - SLACK_X
	bcs @gone
	SEEN him_y, <stood_y, SCREEN_H, NEAR_Y - SLACK_Y
	bcc @box
@gone:	jmp not_held
@box:	; the box at the bottom has opened: he has to stand above it
	jsr box_below
	bcc :+
	lda <him_y
	sec
	sbc #BOX_LINE
	sta <goes_y
	INSIDE goes_y, #EDGE, cam_most_y
	sec
	sbc <lean_goal + 2
	sta f:hold_y
:	jmp holds

; a_mark: is the record X nobody whom the picture could show? Carry set: yes, a mark for a place, or a part of the building. Changes A.
a_mark:	lda f:RECORDS + r_type,x
	beq @yes
	cmp #TYPE_PLACE			; the scripts' mark: nothing is drawn of it, and of type 0 neither
	beq @yes
	cmp #TYPE_SHUTTER_BIG		; and parts of the building: the script shows what happens there
	beq @yes
	cmp #TYPE_ALMOND_LIFT
	beq @yes
	clc
	rts
@yes:	sec
	rts
; box_below: carry set: the box at the bottom hides him (him_y; the picture is at stood_y). Changes A
box_below:
	lda box_on
	beq @no
	lda box_high
	bne @no
	lda <him_y
	sec
	sbc <stood_y
	bmi @no
	cmp #BOX_LINE + 1
	rts
@no:	clc
	rts

nobody_there:
	; It is on a mark for a place: the script's camera goes on, and the next steps look whether somebody comes to stand there
	lda fade_state			; in the dark the script's camera goes
	bne :+
	jsr goes_on
	ora #WAITS
	sta f:cam_held
	clc
	rts
:	jmp not_held
asked:
	; the script has just turned its camera to somebody else: does the picture stand for him?
	jsr a_mark
	bcs nobody_there
	lda fade_state			; nobody sees it go
	bne :-
	; Where does he need the picture?
	NEAREST him_x, stood_x, goes_x, SCREEN_W, NEAR_X
	INSIDE goes_x, <cam_least_x, cam_most_x
	NEAREST him_y, stood_y, goes_y, SCREEN_H, NEAR_Y
	jsr box_below
	bcs :+
	lda <goes_y			; when it has to go down for him anyway, it goes so far that a box will not hide him either
	sec
	sbc <stood_y
	beq @high_enough
	bmi @high_enough
:	lda <him_y
	sec
	sbc #BOX_LINE
	sta <goes_y
@high_enough:
	INSIDE goes_y, #EDGE, cam_most_y
	cmp <stood_y
	bne @moves
	lda <goes_x
	cmp <stood_x
	bne @moves
	jmp @takes			; it stands
@moves:	; only if the one whom the camera leaves stays in the picture
	lda f:hold_with
	cmp #WITH_HIM
	beq @quote
	bcs @not
	tax
	jsr a_mark
	bcs @not
	HIS_MIDDLE with_x, r_x
	HIS_MIDDLE with_y, r_y
	bra @both
@not:	jmp not_held
@quote:	lda <p_flags
	and #PLAYER_HIDDEN
	bne @not
	PIXELS p_x
	clc
	adc #CORNER
	sta <with_x
	PIXELS p_y
	clc
	adc #CORNER
	sta <with_y
@both:	SEEN with_x, <goes_x, SCREEN_W, HALF_HIS
	bcs @stay
	SEEN with_y, <goes_y, SCREEN_H, HALF_HIS
	bcc @takes
@stay:	; not both with the margin: it stands when both are whole in it
	SEEN with_x, <stood_x, SCREEN_W, HALF_HIS
	bcs @not
	SEEN with_y, <stood_y, SCREEN_H, HALF_HIS
	bcs @not
	SEEN him_x, <stood_x, SCREEN_W, HALF_HIS
	bcs @not
	SEEN him_y, <stood_y, SCREEN_H, HALF_HIS
	bcs @not
	lda f:cam_held			; he may be as near to the edge as that
	ora #TIGHT
	sta f:cam_held
	lda <stood_x
	sta <goes_x
	lda <stood_y
	sta <goes_y
@takes:	lda <goes_x
	sec
	sbc <lean_goal
	sta f:hold_x
	lda <goes_y
	sec
	sbc <lean_goal + 2
	sta f:hold_y
begins:
	; The picture stands from now on, hold_x and hold_y say where. The script's camera begins beside it, where ours is now
	lda f:cam_held
	lsr a
	bcs @stands				; the picture stood already: the script's camera goes on from where it is
	ldx #6
:	lda <cam_x_at,x
	sta f:far_x_at,x
	dex
	dex
	bpl :-
@stands:
	lda f:cam_held
	and #LEAVES | TIGHT | STILL
	ora #HOLDS
	sta f:cam_held
holds:
	; One step of both: first the script's, as if nothing were held, then ours on its way to hold_x, hold_y
	jsr far_and_near
	jsr follow_x_far
	jsr follow_y_far
	jsr inside
	.if CAMERA_AFTER
	lda <view_y			; step_view lets no part of a pixel stand in front of the edge
	cmp #EDGE
	bcs :+
	lda #EDGE * PIXEL
	sta <cam_y_at
	stz <cam_y_at + 2
:	lda <view_x
	cmp <cam_least_x
	bcs :+
	lda <cam_least_x + 2
	sta <cam_x_at
	lda <cam_least_x + 4
	sta <cam_x_at + 2
:
	.endif
	jsr far_and_near
	lda f:hold_x
	jsr pixel_to_rx
	jsr camera_x
	jsr stands_still
	lda f:hold_y
	jsr pixel_to_rx
	jsr camera_y
	sec
	rts
; stands_still: a still picture that is less than half a pixel from its place is there: else the fine adjustment to him moves it by a pixel once more when he stirs. D = PLAYER_PAGE. Changes A.
stands_still:
	lda f:cam_held
	and #STILL
	beq @done
	lda <cam_x_at + 1
	lsr a
	sec
	sbc f:hold_x
	inc a
	cmp #2
	bcs @done			; more than a pixel
	lda f:hold_x
	xba
	and #$FF00
	asl a				; low word of its place, 1/512 pixel
	sec
	sbc <cam_x_at
	clc
	adc #PIXEL / 2 - 1
	cmp #PIXEL - 1
	bcs @done
	lda f:hold_x
	jsr pixel_to_rx
	lda <rx
	sta <cam_x_at
	lda <ry
	sta <cam_x_at + 2
@done:	rts

; hands_back: he has the controls again and the picture stood: the script's camera, which went on beside it, is the camera now, and what the picture stands beside it is the lean's, which goes home softly.
; Only as far as the lean may go; else the camera goes on from the picture's place. D = PLAYER_PAGE. Changes everything.
.macro HANDS_BACK n, spare, original
	.local keeps, done
	lda f:far_x_at + 2 * n + 1
	lsr a
	jsr original
	sta <lean_edge + n
	lda <cam_x_at + 2 * n + 1
	lsr a
	sec
	sbc <lean_edge + n
	cmp #2 * (spare) + 1
	bcs keeps
	lda <cam_x_at + 2 * n
	sec
	sbc f:far_x_at + 2 * n
	tay
	lda <cam_x_at + 2 * n + 2
	sbc f:far_x_at + 2 * n + 2
	lsr a
	tya
	ror a				; 1/256 pixel
	clc
	adc <lean_at + n
	sta <lean_at + n
	clc
	adc #$0080
	xba
	and #$00FF
	cmp #$0080
	bcc :+
	ora #$FF00
:	sta <lean_x + n
	stz <lean_goal + n
	stz <lean_speed + n
	lda f:far_x_at + 2 * n
	sta <cam_x_at + 2 * n
	lda f:far_x_at + 2 * n + 2
	sta <cam_x_at + 2 * n + 2
	bra done
keeps:	GOES_ON n
done:
.endmacro
hands_back:
	HANDS_BACK 0, SPARE_W, original_x
	HANDS_BACK 2, SPARE_H, original_y
	lda #GOES_HOME
	sta <cam_cast
	rts

; still_there: a room begins with a script that has a still picture: it stands there from the first frame on, and the script's camera on him beside it. Behind camera_place. Any D. Changes everything.
still_there:
	phd
	lda #PLAYER_PAGE
	tcd
	ldx #6
:	lda <cam_x_at,x
	sta f:far_x_at,x
	dex
	dex
	bpl :-
	lda <view_y
	sta f:hold_y
	lda f:hold_x
	jsr pixel_to_rx
	lda <rx
	sta <cam_x_at
	lda <ry
	sta <cam_x_at + 2
	.if STEPS = 60
	stz <cam_share			; follow_other, not the usual way
	.endif
	lda #STILL | HOLDS
	sta f:cam_held
	pld
	jmp view_inside
; far_and_near: the script's camera and ours change places. Changes A, X, Y.
far_and_near:
	ldx #6
:	lda f:far_x_at,x
	tay
	lda <cam_x_at,x
	sta f:far_x_at,x
	tya
	sta <cam_x_at,x
	dex
	dex
	bpl :-
	rts
; pixel_to_rx: rx, ry = the pixel A in 1/512 pixel, 4 bytes. Changes A.
pixel_to_rx:
	pha
	xba
	and #$FF00
	asl a
	sta <rx
	pla
	asl a
	xba
	and #$00FF
	sta <ry
	rts

; moved_picture: a quake, or a script in which the camera goes with who walks and speaks (lean.s): the picture lies beside the camera's own place.
; How Quote keeps his place against the camera (steady_x, steady_y) has nothing to do with the lean.
; In and out: view_x, view_y.
; Changes: everything but D = PLAYER_PAGE.
moved_picture:
	lda <cam_cast
	beq :+
	jsr scene_lean
:	lda <quake_weak
	ora <quake_strong
	.if STEPS <> 50
	ora <quake_seen_x
	ora <quake_seen_y
	.endif
	beq :+
	jsr quake
	jsr place_exactly
:	lda <view_x
	clc
	adc <lean_x
	sta <view_x
	lda <view_y
	clc
	adc <lean_y
	sta <view_y
	rts

; keep_x, keep_y: the camera follows somebody else while the player moves him (a boss, the guide of the rooms 84 and 85): where the original's wider picture still shows him, ours goes as far aside
; as it must to show him too. So it never leaves the original's. In a scene the script decides who is seen; one that is at once wherever it goes would jump then, so it does this always.
; In and out: rx, ry = where the camera wants its corner. D = PLAYER_PAGE. Change A, X, bx.
.macro KEEP_HIM player, wide, size
	.local moved, right, back, done
	lda <cam_who
	beq done
	lda <p_flags
	and #PLAYER_HIDDEN
	bne done
	lda <cam_mode
	beq :+
	lda <game_flags
	and #GAME_CONTROL
	beq done
:	PIXELS rx
	sta <bx
	PIXELS player
	sec
	sbc <bx
	sec
	sbc #(size) - HOLD_MARGIN - CENTRE
	beq done
	bpl right
	clc
	adc #(size) - 2 * HOLD_MARGIN
	bpl done
	cmp #.loword(-((wide) - (size)) / 2)
	bcs moved
	lda #.loword(-((wide) - (size)) / 2)
	bra moved
right:	cmp #((wide) - (size)) / 2 + 1
	bcc moved
	lda #((wide) - (size)) / 2
moved:	ldx #0				; x 512
	xba
	and #$FF00
	asl a
	bcc back
	dex
back:	clc
	adc <rx
	sta <rx
	txa
	adc <ry
	sta <ry
done:	rts
.endmacro
keep_x:	KEEP_HIM p_x, 320, SCREEN_W
keep_y:	KEEP_HIM p_y, 240, SCREEN_H

; view_inside: what the screen shows after the camera was put somewhere: view_x, view_y, draw_x, draw_y. Any D. Changes A, Y.
view_inside:
	phd
	lda #PLAYER_PAGE
	tcd
	jsr inside
	jsr place_exactly
	pld
	rts

; inside: the camera inside of the room, and its pixel. The original's limits: the lower one lets the last pixel through, the upper one
; comes after it. (At 60 steps nobody sees a difference between this and step_view's own.) Changes A, Y.
.macro LIMIT_PLACE at, highest, lowest
	.local low, high, done
	.ifblank lowest
	lda at
	sec
	sbc #(EDGE - 1) * PIXEL + 1
	lda at + 2
	sbc #0
	bpl high
	lda #EDGE * PIXEL
	sta at
	stz at + 2
	.else
	lda at
	sec
	sbc lowest + 2
	tay
	lda at + 2
	sbc lowest + 4
	bpl high
	inc a
	bne low
	cpy #.loword(1 - PIXEL)
	bcs high
low:	lda lowest + 2
	sta at
	lda lowest + 4
	sta at + 2
	.endif
high:	lda highest + 2
	cmp at
	lda highest + 4
	sbc at + 2
	bvc :+
	eor #$8000
:	bpl done
	lda highest + 2
	sta at
	lda highest + 4
	sta at + 2
done:
.endmacro
inside:
	LIMIT_PLACE cam_x_at, cam_most_x, cam_least_x
	LIMIT_PLACE cam_y_at, cam_most_y
	PIXELS cam_x_at
	sta <view_x
	PIXELS cam_y_at
	sta <view_y
	rts

; place_exactly: he is drawn just where he is: draw_x, draw_y. D = PLAYER_PAGE. Changes A.
place_exactly:
	PIXELS p_x
	EXACT_PLACE draw_x, view_x, steady_x, steady_fx
	PIXELS p_y
	EXACT_PLACE draw_y, view_y, steady_y, steady_fy
	rts

STRONG_JOLT	= 5
; quake: one step of a quake: the picture jolts by a random number of pixels, up to 5 sideways and 3 up and down, or 1 when it is weak. 0x40EF7D.
; The camera itself moves, so it swings back. A strong one hides a weak one.
; In and out: D = PLAYER_PAGE; view_x, view_y; cam_x_at, cam_y_at; quake_strong or quake_weak, one less. Changes A, X, Y, bx.
; At 60 steps it jolts when the clock of 50 ticks, as often as there. In the frame between, the camera goes on as in every frame, by a pixel at most, so the picture stays where the jolt has put it.
; Only near the room's edge would the limits above and the camera's pull take the whole jolt back: there that frame shows the same place again.
.if STEPS <> 50
.macro AT_EDGE seen, view, least, most
	.local edge, done
	lda <view			; inside of the limits: `inside`, or step_view itself, was here just now
	sec
	sbc least
	cmp #STRONG_JOLT + 1
	bcc edge
	lda <most
	sbc <view			; C = 1
	cmp #STRONG_JOLT + 1
	bcs done
edge:	inc <seen			; it was 0
done:
.endmacro
.macro HOLD_JOLT seen, view, at
	.local done
	lda <seen
	beq done
	sta <view
	asl a				; x 512
	xba
	tay
	and #$FF00
	sta <at
	tya
	and #$00FF
	sta <at + 2
done:
.endmacro
between:
	HOLD_JOLT quake_seen_x, view_x, cam_x_at
	HOLD_JOLT quake_seen_y, view_y, cam_y_at
no_quake:
	rts
quake:
	lda step50
	beq between
	stz <quake_seen_x
	stz <quake_seen_y
	lda <quake_weak
	ora <quake_strong
	beq no_quake
	AT_EDGE quake_seen_x, view_x, <cam_least_x, cam_most_x
	AT_EDGE quake_seen_y, view_y, #EDGE, cam_most_y
	jsr jolt
	lda <quake_seen_x
	beq :+
	lda <view_x
	sta <quake_seen_x
:	lda <quake_seen_y
	beq :+
	lda <view_y
	sta <quake_seen_y
:	rts
jolt:
.else
quake:
.endif
	lda <quake_strong
	beq @weak
	dec <quake_strong
	ldx #.loword(-STRONG_JOLT)
	ldy #STRONG_JOLT
	jsr random_between
	jsr @sideways
	ldx #.loword(-3)
	ldy #3
	bra @both
@weak:	dec <quake_weak
	ldx #.loword(-1)
	ldy #1
	jsr random_between
	jsr @sideways
	ldx #.loword(-1)
	ldy #1
@both:	jsr random_between
	pha
	clc
	adc <view_y
	sta <view_y
	pla
	ldx #cam_y_at - cam_x_at
	bra @move
@sideways:
	pha
	clc
	adc <view_x
	sta <view_x
	pla
	ldx #0
@move:	; the camera by A pixels
	ldy #0
	xba
	and #$FF00
	asl a				; x 512: at most 5 pixels
	bpl :+
	dey
:	sta <bx
	clc
	adc <cam_x_at,x
	sta <cam_x_at,x
	tya
	adc <cam_x_at + 2,x
	sta <cam_x_at + 2,x
	lda f:cam_held
	lsr a
	bcc :+
	lda <bx				; and the script's camera beside it
	clc
	adc f:far_x_at,x
	sta f:far_x_at,x
	tya
	adc f:far_x_at + 2,x
	sta f:far_x_at + 2,x
:	rts

; ---------------------------------------------------------------- his picture: 0x414BF0

.macro STEP_SOUND
	lda #SOUND_STEP
	jsr sound_new
.endmacro

; picture: which of his twelve pictures is shown, whether he is seen at all in this frame, and the sound of his steps. 0x414BF0.
; In:      D = PLAYER_PAGE; keys, p_touch, p_flags, p_invincible, p_up, p_down, p_yspeed.
; Out:     p_frame; p_shown = 0: he is not drawn; hud_hurt = not 0 while he blinks out, for the line of life; p_on_floor.
; Changes: A, X, Y, bx.
picture:
	lda <p_flags
	bit #PLAYER_HIDDEN
	beq @visible
	stz <p_shown			; what blinks with him goes on
	ldx <p_invincible
	beq :+
	lda f:blinks,x
	and #$00FF
	tax
:	stx hud_hurt
	rts
@dead:	lda script_wanted		; in the step of his death he forgets that he walked
	cmp #SCRIPT_DEATH
	bne @seen
	stz <p_walks
	bra @seen
@visible:
	and #PLAYER_ALIVE
	sta <p_shown
	beq @dead
@seen:	ldx <p_invincible		; he blinks
	beq @blink_known
	lda f:blinks,x
	and #$00FF
	tax
	beq :+
	stz <p_shown
:
@blink_known:
	stx hud_hurt
	lda <p_touch
	and #TOUCH_FLOOR
	sta <p_on_floor
	beq @air
	lda <p_flags
	lsr a
	.assert PLAYER_ASKS = 1, error, "p_flags"
	bcs @away
@ground:
	lda <keys
	bit #PAD_LEFT | PAD_RIGHT
	beq @stands
	ldx #1				; the first of four pictures
	bit #PAD_UP
	beq :+
	ldx #6
:	stx <bx
	stx <p_walks			; not 0
	ldy <p_frame
	lda <p_frame_time
	inc a
	cmp #T_5
	bcc @same
	iny
	tya
	sec
	sbc <bx
	cmp #1				; the second and the fourth: a foot comes down
	beq :+
	cmp #3
	bne @quiet
:	phy
	STEP_SOUND
	ply
@quiet:	lda #0
@same:
	; behind the fourth picture comes the first again
	sta <p_frame_time
	tya
	sec
	sbc <bx
	cmp #4
	bcc :+
	ldy <bx
:	sty <p_frame
	rts
@stands:
	ldx #0
	bit #PAD_UP
	beq :+
	ldx #5
:	stx <p_frame
	lda <p_walks
	beq :+
	stz <p_walks
	STEP_SOUND
:	rts
@away:	; he has turned to look at something
	lda <p_away
	bne :+
	lda #PLAYER_ASKS		; a script has ended it
	trb <p_flags
	bra @ground
:	lda #FRAME_AWAY
	sta <p_frame
	rts
@air:
	; up, down, or by whether he falls
	lda <p_flags
	lsr a
	bcc :+
	lda <p_away
	bne :+
	lda #PLAYER_ASKS
	trb <p_flags
:	lda <p_up
	beq :+
	lda #6
	bra @set
:	lda <p_down
	beq :+
	lda #10
	bra @set
:	ldx #1
	lda <p_yspeed
	beq :+
	bpl @in_the_air
:	ldx #3
@in_the_air:
	txa
@set:	sta <p_frame
	rts

.segment "ENGINE_DATA"
; Which of the 8 pictures in a row each of his 12 frames shows: 0 stands, 1 and 2 walk, 3 looks up, 4 and 5 walk so, 6 looks down in the air,
; 7 from behind
frame_cells:	.byte 0, 1, 0, 2, 0, 3, 4, 3, 5, 3, 6, 7
.if CAMERA_AFTER
camera_shares:	.word 0, 27454, 13690, 6836	; x 524288, for the divisors 1, 16, 32, 64
him_shares:	.word 0, 6864, 3422, 1709	; x 131072: for distances in 1/256 pixel and ways in 1/512
.else
halvings:	.word 0, 4, 5, 6
one_less:	.word 0, 15, 31, 63
.endif
; Not drawn when this is 1, by the steps that he cannot be hurt. The original: half of the number is odd
blinks:
.repeat T_128 + 1, T
	.byte (T * 50 / STEPS / 2) & 1
.endrepeat
