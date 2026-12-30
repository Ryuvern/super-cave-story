; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Quote on something that moves, for the picture alone. 60 steps only. The places are in
; 1/512 pixel (PIXEL = 512), as everywhere in the engine.
; ride_shown: he stands on something, or it holds him from the side (ride_x, ride_y): then he is drawn whole pixels beside its picture, and as long as his distance to it in the room stays the
; same this number does, too. Each of the two rounded for himself would make him tremble on the moving blocks of the Labyrinth in one picture of three: the drawing keeps what moves where it was until it is
; 3/4 pixel away (HELD, src/sprites/loop.inc), and he would be drawn at the pixel of his own place. While he walks on it view.s says where he is.
; Its own way gets even, too: when it goes half a pixel or more against the screen in a picture it is shown at the nearest pixel, which HELD then keeps. HELD alone would let it wait and go two pixels then.
; Behind the camera and before all who read draw_x, draw_y. FAR, DB = 0, any D. Changes A, X, Y. Nothing carries or pushes him: 15 cycles in a picture. On a block 958, 1533 at most; on a boss 1149, 1771 at most; the camera is in it, which draw_camera reckons again.
.include "engine.inc"
.include "player.inc"
.if STEPS <> 50
.import part_shown : far
.import d_low_x : far, d_low_y : far, d_held_x : far, d_held_y : far, d_cam_x : far, d_cam_y : far	; the drawing's page (draw_names.s)
.import scan_camera : far, exact : abs	; draw.s
.export ride_shown : far
.segment "BWREST2" : far
; ride_shown, for each direction. In the last picture:
.macro RIDE_WORDS way
.ident(.concat("ride_who_", way)):	.res 2	; who it was, a handle
.ident(.concat("ride_far_", way)):	.res 2	; how far Quote was from it in the room, 1/512 pixel
.ident(.concat("ride_beside_", way)):	.res 2	; so many pixels his picture was beside it
.ident(.concat("ride_at_", way)):	.res 2	; its place against the camera, 1/512 pixel, low word
.endmacro
	RIDE_WORDS "x"
	RIDE_WORDS "y"
BOSS_HANDLE	= $F000			; bosses.inc
ZONE_X		= -8			; the drawing counts from 16 pixels right of the screen's edge and 16 above it (draw.inc), from the middle of the record; he from his corner, 8 pixels before his middle
ZONE_Y		= 24
SAME		= 8			; 1/512 pixel: his distance has not changed. Who moves by whole steps of the original and he are not always rounded alike
FAST		= PIXEL / 2
HOLD_X		= HOLD_ACROSS
HOLD_Y		= HOLD_DOWN

; SISTERS: another one of its kind that moves with it, as two blocks above each other do, stays in line with it: it gets the same pixel A. They stand behind each other in the list. Keeps A, X
.macro SISTERS r_place, r_shown
	sta ride_pixel
	stx ride_this
	lda f:RECORDS + r_place,x
	sta ride_place
	lda f:RECORDS + r_type,x
	sta ride_type
	.repeat 2, i
	lda f:RECORDS + r_next + i * (r_prev - r_next),x
	tax
	lda f:RECORDS + r_place,x
	cmp ride_place
	bne :+
	lda f:RECORDS + r_type,x
	cmp ride_type
	bne :+
	lda ride_pixel
	sta f:RECORDS + r_shown,x
:	ldx ride_this
	.endrepeat
	lda ride_pixel
	rts
.endmacro

; RIDE x or y ...: zone: so many pixels the drawing's count for a record is before his
.macro RIDE rides, who, far, beside, at, place, r_place, r_shown, draw, view, lean, steady, steady_f, low, held, cam, hold, zone, down, sisters
	.local go, stands, moves, slow, shown, seen, new, own, attached, near, rests, keeps, done
	lda f:rides
	bne :+
	jmp done
:	tax
	cmp f:who
	beq go
	lda f:who			; another one than in the last picture: he may touch two in turn, one in each step. As long as he keeps his distance to the first one he stays with it
	beq go
	tax
	lda place
	sec
	sbc f:RECORDS + r_place,x
	sec
	sbc f:far
	clc
	adc #SAME
	cmp #2 * SAME + 1
	bcc go
	lda f:rides
	tax
go:	cpx #BOSS_HANDLE
	bcc :+
	jsr ride_part
	lda f:RECORDS + r_shown,x
	jmp seen
:	; is it held?
	txy
	lda f:RECORDS + r_behind,x
	tax
	lda f:RECORDS + r_draw,x
	tyx
	cmp #$8000
	bcc stands
	bit #hold
	bne moves
stands:	; no: with the level
	lda f:RECORDS + r_place,x
	sec
	sbc ride_cam + down
	sta f:at
	lda f:RECORDS + r_place + 1,x
	.if down
	clc				; the drawing's camera down is wanted so (loop.inc)
	.else
	sec
	.endif
	sbc f:cam
	lsr a
	bra shown
moves:	; how far has it gone against the screen?
	lda f:RECORDS + r_place,x
	sec
	sbc ride_cam + down
	tay
	sec
	sbc f:at
	clc
	adc #FAST
	sta ride_way			; more than 2 * FAST: that far or more
	tya
	sta f:at
	; HELD, and which of the two pixels is the nearer one. The lowest byte of the camera's place is in d_low, a quarter of a pixel less
	lda f:RECORDS + r_place - 1,x
	sec
	sbc f:low
	tay
	lda f:RECORDS + r_place + 1,x
	sbc f:held
	lsr a
	bcs shown			; it is there
	sta ride_pixel
	lda #2 * FAST
	cmp ride_way
	bcs slow
	txa
	cmp f:who
	bne slow			; one that he has only just come to is not touched
	lda ride_pixel
	cpy #$8000
	bcs :+
	dec a
	and #$7FFF
:	jsr sisters
	bra shown
slow:	lda ride_pixel
	cmp f:RECORDS + r_shown,x
	beq seen
	dec a
	and #$7FFF
shown:	sta f:RECORDS + r_shown,x
seen:	asl a
	cmp #$8000
	ror a
	sta ride_pixel
	; his distance in the room
	lda place
	sec
	sbc f:RECORDS + r_place,x
	tay
	txa
	cmp f:who
	bne new
	tya
	sec
	sbc f:far
	clc
	adc #SAME
	cmp #2 * SAME + 1
	tya
	sta f:far
	bcc attached
own:	lda draw			; he goes on it: view.s has placed him
	sec
	sbc view
	sec
	sbc ride_pixel
	sta f:beside
	jmp done
new:	sta f:who
	tya
	sta f:far
	.if down = 0
	txa
	cmp f:ride_y
	beq own				; he has come down on it: the next picture knows whether he stays
	tya				; it holds him from the side: he is right at it, whole pixels from its middle
	bra near
	.endif
attached:
	lda f:beside			; is his place less than a pixel from there?
	clc
	adc #.loword(zone)
	xba
	and #$FF00
	asl a
	sta ride_way
	tya
	sec
	sbc ride_way
	clc
	adc #PIXEL - 1
	cmp #2 * PIXEL - 1
	bcc keeps
	cmp #3 * PIXEL - 1		; no: when he comes to rest on it he may be up to two pixels from there: one of them is enough
	bcs :+
	lda f:beside
	inc a
	bra rests
:	cmp #.loword(-PIXEL)
	bcc :+
	lda f:beside
	dec a
	bra rests
:	tya				; further: the nearest pixel
near:	clc
	adc #PIXEL / 2
	.repeat 9
	cmp #$8000
	ror a
	.endrepeat
	sec
	sbc #.loword(zone)
rests:	sta f:beside
keeps:	lda f:beside
	clc
	adc ride_pixel
	pha
	clc
	adc view
	sta draw
	pla
	clc
	adc lean			; and from there he goes on when he walks (HOLD_STEADY)
	sta steady
	xba
	and #$FF00
	asl a
	sta steady_f
done:
.endmacro
; Scratch: the contact's words, which nobody needs any more in this frame
ride_cam	= w_dx			; the camera's place, 1/512 pixel, low words
ride_way	= w_1
ride_pixel	= w_2
ride_this	= w_upper
ride_place	= w_lower
ride_type	= w_back
.assert w_dy = w_dx + 2, error, "ride_cam"
.segment "BOSSDRAW"			; the bank of the sprites is full
.a16
.i16
; far. First the camera, then the same for each of the two directions: whom does he keep his distance to, where is
; that one's picture, and how many pixels beside it does he stand
ride_shown:
	lda f:ride_x			; nobody holds him in this step, but in the last picture one did: when he runs against something that is so in every second step. When he is still as far from it he stays beside it
	bne :+
	lda f:ride_last
	sta f:ride_x
	lda #0
:	sta f:ride_last
	stz ride_this
	phd				; the camera of this picture as the drawing will have it: d_low, d_held, d_cam, exact
	pea $3600			; the drawing's page
	pld
	jsl scan_camera
	pld
	lda exact			; draw.s
	sta ride_cam
	lda lean_y
	xba
	and #$FF00
	asl a
	clc
	adc cam_y_at
	sta ride_cam + 2
	RIDE ride_x, ride_who_x, ride_far_x, ride_beside_x, ride_at_x, p_x, r_x, r_sx, draw_x, view_x, lean_x, steady_x, steady_fx, d_low_x, d_held_x, d_cam_x, HOLD_X, ZONE_X, 0, sisters_x
	RIDE ride_y, ride_who_y, ride_far_y, ride_beside_y, ride_at_y, p_y, r_y, r_sy, draw_y, view_y, lean_y, steady_y, steady_fy, d_low_y, d_held_y, d_cam_y, HOLD_Y, ZONE_Y, 2, sisters_y
	rtl
; r_sx, r_sy of the boss's part X as they will be in this picture; both directions mostly ask for the same one. Keeps X
ride_part:
	cpx ride_this
	beq :+
	stx ride_this
	txa
	sec
	sbc #BOSS_HANDLE
	tax
	jsl part_shown
	ldx ride_this
:	rts
sisters_x:
	SISTERS r_x, r_sx
sisters_y:
	SISTERS r_y, r_sy
.endif
