; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; draw_boss: the living parts of the room's boss, the last part first, as the original draws them (0x472770): what is drawn later is in
; front. For each part it finds the place of its picture on the screen, with the shake of a hit in it; then the part is the body on layer 2
; (LOOK_BODY, body.s) or a picture of sprites (picture.s).
; A part with r_look = 0 has no picture. The numbers that rise from a part are not here: step_boss asks for them.
;
; One rule for the place, for every part and the same as for objects: what moves keeps its place on the screen
; until it is really 3/4 of a pixel away from there; what stands goes with the level. Nobody has to say which of both: a part stands when it
; has had the same place in STILL_PICTURES pictures (at 60 steps a second a boss that moves can pause for one of them).
.include "bosses.inc"
.include "names.inc"
.import d_held_x : far, d_held_y : far, d_low_x : far, d_low_y : far, d_cam_x : far, d_cam_y : far, d_at : far	; the drawing's page (src/join/draw_names.s)
.import layer_begin, layer_end, boss_body, body_turn, boss_picture, boss_colours
.import boss_front : far
.export draw_boss, part_corner

.assert PART_AT = .loword(BOSS_RECORDS) .and PARTS_ALL = BOSS_PARTS .and LAYER_VARS + $4000 = BOSS_LAYER_VARS, error, "drawing.inc and bosses.inc: the parts"
.assert part_row_to = r_xmark .and part_x = r_x .and part_y = r_y .and part_dir = r_dir .and part_type = r_type .and part_draw = r_draw .and part_look = r_look, error, "drawing.inc and record.inc"
.assert part_sx = r_sx .and part_sy = r_sy .and part_pic = r_pic .and part_shows = r_behind .and part_row = r_parent .and still_x = r_floor .and still_y = r_low .and was_x = r_span_x .and was_y = r_span_y .and PART_BYTES = RECORD_SIZE, error, "drawing.inc and record.inc"
.assert UNIT_SHIFT = 9, error, "HELD and SHOWN count from half pixels"

PARTS_BANK	= BOSS_RECORDS & $FF0000
LEFT_ZONE	= 16			; what the drawing counts from: 16 pixels right of the screen's edge and 16 above it (draw.inc)
UP_ZONE		= 16
BESIDE		= $8000			; in still_x, still_y
DRAWING_PAGE	= $3600			; DRAW_D of draw.inc
; What bosses.inc and drawing.inc say, for src/join/agree.s: src/sprites has the same numbers
.export parts_say_first : far = BOSS_HANDLE, parts_say_last : far = BOSS_HANDLE + (BOSS_PARTS - 1) * PART_BYTES, parts_say_lent : far = ROW_LENT
.export parts_say_frames : far = DRAWN_FRAMES
SLEEPER_BESIDE	= 64			; one who sleeps so far beside the screen has nothing on it: 40 pixels from part 0's middle at most, and what a camera moves
.assert (d_at & $FFFF00) = DRAWING_PAGE, lderror, "DRAWING_PAGE is not the drawing's"

; SHOWN: A = the pixel where part X is, from the drawing's zone, with its sign. Keeps X, Y. The part's `was`, `still` and `shown` are for the next
; picture.
; carry: as the drawing's own subtraction for this direction wants it (draw_cam_y is one less)
; still: pictures until the part counts as standing; then BESIDE + the camera's pixel, for which it stays where it was held last (that may be one
; pixel beside its place); 0 = with the level, from the camera's next pixel on. A part that is not drawn for a while loses nothing by it.
.macro SHOWN place, was, still, shown, low, held, camera, carry
	.local @held, @moves, @stands, @beside, @level, @moved, @keep, @done
	lda a:PART_AT + place,x
	cmp a:PART_AT + was,x
	bne @moves
	lda a:PART_AT + still,x
	beq @stands
	bmi @beside
	dec a
	bne :+
	lda f:camera
	ora #BESIDE
:	sta a:PART_AT + still,x
	bra @held
@moves:	sta a:PART_AT + was,x
	lda #STILL_PICTURES
	sta a:PART_AT + still,x
@held:	lda a:PART_AT + place - 1,x	; HELD of src/sprites/loop.inc, and its sign
	cmp f:low
	lda a:PART_AT + place + 1,x
	sbc f:held
	lsr a
	bcs @moved
	cmp a:PART_AT + shown,x
	beq @keep			; it is up to half a pixel before the one where it was shown
	dec a
	and #$7FFF
@moved:	sta a:PART_AT + shown,x
@keep:	asl a
	cmp #$8000
	ror a
	bra @done
@beside:
	eor f:camera
	asl a				; without BESIDE
	bne @level
	lda a:PART_AT + place + 1,x
	carry
	sbc f:camera
	lsr a
	sec
	sbc a:PART_AT + shown,x		; 15 bits
	beq @level			; it is right there: from now on the short way
	asl a
	inc a
	inc a
	cmp #2 * 2 + 1
	bcs @level			; far away: "was" sees 128 pixels as no way at all
	lda a:PART_AT + shown,x
	bra @keep
@level:	stz a:PART_AT + still,x
@stands:				; with the level: whole pixels less whole pixels
	lda a:PART_AT + place + 1,x
	carry
	sbc f:camera
	lsr a
	sta a:PART_AT + shown,x
	asl a
	cmp #$8000
	ror a
@done:
.endmacro

; CORNER: bd_x, bd_y = the upper left corner of part X's view box on the screen. Keeps X.
.macro CORNER
	.local @right, @still
	SHOWN part_x, was_x, still_x, part_sx, d_low_x, d_held_x, d_cam_x, sec
	ldy a:PART_AT + part_dir,x
	cpy #DIR_LEFT
	bne @right
	clc
	adc #LEFT_ZONE
	sec
	sbc a:PART_AT + r_view_front,x	; the picture's front is where the part looks
	bra :+
@right:	clc
	adc #LEFT_ZONE
	sec
	sbc a:PART_AT + r_view_back,x
:	ldy a:PART_AT + r_shaking,x	; a pixel to the right while bit 1 of the count is set, else one to the left
	beq @still
	dec a
	sta <bd_x
	tya
	and #2
	clc
	adc <bd_x
@still:	sta <bd_x
	SHOWN part_y, was_y, still_y, part_sy, d_low_y, d_held_y, d_cam_y, clc
	sec
	sbc #UP_ZONE
	sec
	sbc a:PART_AT + r_view_top,x
	sta <bd_y
.endmacro

.segment "BOSSDRAW"
.a16
.i16
; part_corner: bd_x, bd_y = the corner of part X on the screen (CORNER). NEAR, D = $3000, DB = $41. Keeps X. Changes A, Y
part_corner:
	CORNER
	rts

.if STEPS <> 50
; part_shown: r_sx, r_sy of a part as draw_boss will find them in this picture, and nothing else of it changes. src/join/ride.s asks it for
; the part that carries Quote or holds him, before the boss is drawn. FAR, behind draw_camera, any D and DB. In: X = the part as a handle, less
; BOSS_HANDLE. Keeps X, D, DB. Changes A, Y, bd_x, bd_y.
.export part_shown : far
part_shown:
	phb
	phd
	pea $3000
	pld
	pea .loword(^BOSS_RECORDS * $0101)
	plb
	plb
	lda a:PART_AT + still_x,x
	pha
	lda a:PART_AT + still_y,x
	pha
	lda a:PART_AT + was_x,x
	pha
	lda a:PART_AT + was_y,x
	pha
	jsr part_corner
	pla				; draw_boss counts these on for itself
	sta a:PART_AT + was_y,x
	pla
	sta a:PART_AT + was_x,x
	pla
	sta a:PART_AT + still_y,x
	pla
	sta a:PART_AT + still_x,x
	pld
	plb
	rtl
.endif

; draw_boss: behind draw_camera, before the objects. FAR, D = DRAW_D (the drawing's page), DB = 0, keeps both. Changes A, X, Y. In a room with no boss
; 7 cycles and the return. A part that is not alive or has no picture: 19 or 29 cycles.
; When something with high priority is on layer 2, what is drawn after the boss has to be lifted in front of it: then the rest of this frame
; comes back to boss_front (picture.s) before it returns to the platform.
draw_boss:
	ldy boss_there
	bne :+
@none:	rtl
:	lda boss_sleeps			; he waits for the script (frame.s): is he far from the screen?
	beq @draws
	lsr a				; half pixels
	sec
	sbc f:cam_x
	clc
	adc #SLEEPER_BESIDE
	cmp #256 + 2 * SLEEPER_BESIDE
	bcc @draws
	lda f:PARTS_BANK + bl_bands	; ... and the picture before had nothing of him: neither layer 2 nor his colours are to be given back
	ora f:PARTS_BANK + bl_has
	ora f:PARTS_BANK + bl_colours
	ora f:PARTS_BANK + bl_edges	; ... and shows nothing of the room
	beq @none
@draws:	pea $3000			; the bosses' own words are in the page of everybody else
	pld
	phb
	pea .loword(^BOSS_RECORDS * $0101)
	plb
	plb
	lda f:d_at
	sta a:bl_first
	stz a:bl_lender
	ldx a:bl_layer
	beq @parts
	jmp @layer
@parts:
	ldx a:boss_span - PARTS + PART_AT
@after:	sec
	.align 2, $EA			; a jump to an odd address costs a cycle more, and most parts come back here
@next:	txa				; carry is set
	sbc #RECORD_SIZE
	bcc @end
	tax
	lda a:PART_AT + r_type,x
	beq @next
	lda a:PART_AT + r_look,x
	beq @next
	stx <bd_part
	bit #LOOK_BODY
	beq @sprites
	stz a:bl_behind
	jsr body_turn			; from now on others are in front of it
	ldx <bd_part
	bra @after
@end:	jmp @all
@sprites:
	sta <bd_look
	CORNER
	jsr boss_picture
	ldx <bd_part
	jmp @after
@layer:	jsr layer_begin			; X = the part with the body
	bcc :+
	jmp @parts
:
	CORNER
	jsr boss_body			; first of all: its lines are its own
	jmp @parts
@all:	ldx a:bl_sets
	beq :+
	jsr boss_colours
:	ldx a:bl_layer
	beq @done
	jsr layer_end
	lda a:bl_high
	bne @front
@done:	plb
	pea DRAWING_PAGE
	pld
	rtl
@front:	; the frame returns to boss_front first: its address goes between draw_boss's own return and the frame's
	lda f:d_at
	sta a:bl_after
	plb
	pea DRAWING_PAGE
	pld
	tsc
	sec
	sbc #3
	tcs
	lda 4,s
	sta 1,s
	sep #$20
	.a8
	lda 6,s
	sta 3,s
	lda #^boss_front
	sta 6,s
	rep #$20
	.a16
	lda #.loword(boss_front) - 1
	sta 4,s
	rtl
