; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 257
; NAME red_crystal
; BANK 1
; BETWEEN x=crystal_rest_x y=crystal_rest_y
; SHARED crystal_x 4
; SHARED crystal_y 4
; Red crystal (type 257, made by the Doctor, 256, by Sue, 42, and by a script in room 68): it circles around the Doctor. There are two of them: one
; is seen while it flies left, the other while it flies right.
; States: 0 and 1 it hangs still, 10 it circles.
; The original's 0x458360. crystal_x, crystal_y = the place that it is drawn to: the Doctor (263) says where, 256 sets it to 0, and until x is
; something else the crystal hangs still. The one that is seen flying right has an early place in the list, so it passes behind the Doctor.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
.include "shared_long.inc"
OWN_FIELDS
OWN "crystal_rest_x", 2
OWN "crystal_rest_y", 2
CRYSTAL_PULL	= POS($55)
CRYSTAL_FASTEST	= POS($400)
CRYSTAL_PICTURE	= TIME(3)

	ROUTINE red_crystal
	BETWEEN_BEGINS e_crystal_rest_x, e_crystal_rest_y
	lda e_state
	cmp #10
	beq @circles
	jmp @other
	; The second bytes decide, except within half a pixel
@same_x:
	lda e_x
	and #$00FF
	sta w_1
	lda crystal_x
	and #$00FF
	cmp w_1
	beq @x_as_it_is
	bcs @right
	bra @left
@x_as_it_is:
	lda e_xspeed
	bra @x
; State 10: pulled towards the place, across and up or down
@circles:
	lda crystal_x + 1
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_xspeed
	clc
	adc #CRYSTAL_PULL
	cmp #CRYSTAL_FASTEST + 1
	bmi @x
	lda #CRYSTAL_FASTEST
	bra @x
@left:	lda e_xspeed
	sec
	sbc #CRYSTAL_PULL
	cmp #.loword(-CRYSTAL_FASTEST)
	bpl @x
	lda #.loword(-CRYSTAL_FASTEST)
@x:	sta e_xspeed
	MOVE_BY_A e_x
	lda crystal_y + 1
	cmp e_y + 1
	beq @same_y
	bmi @up
@down:	lda e_yspeed
	clc
	adc #CRYSTAL_PULL
	cmp #CRYSTAL_FASTEST + 1
	bmi @y
	lda #CRYSTAL_FASTEST
	bra @y
@same_y:
	lda e_y
	and #$00FF
	sta w_1
	lda crystal_y
	and #$00FF
	cmp w_1
	beq @y_as_it_is
	bcs @down
	bra @up
@y_as_it_is:
	lda e_yspeed
	bra @y
@up:	lda e_yspeed
	sec
	sbc #CRYSTAL_PULL
	cmp #.loword(-CRYSTAL_FASTEST)
	bpl @y
	lda #.loword(-CRYSTAL_FASTEST)
@y:	sta e_yspeed
	MOVE_BY_A e_y

@seen:	lda e_dir			; does it fly the way in which this one is seen?
	jeq @to_right
	dec a
	bne @shown
	lda e_xspeed
	beq @shown
	jpl @hidden
@shown:	lda e_frame
	cmp #2				; the original's number for no picture: it was hidden
	jcs @appears
	lda e_animtimer
	inc a
	cmp #CRYSTAL_PICTURE + 1
	jcs @next
	sta e_animtimer
@end:	BETWEEN_ENDS e_crystal_rest_x, e_crystal_rest_y
@next:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	jmp @end
; The one that is seen while it flies right
@to_right:
	lda e_xspeed
	jpl @shown
@hidden:
	lda e_behind
	cmp #NOT_DRAWN
	beq @counts
	HIDE
	lda #2
	sta e_frame
@counts:
	lda e_animtimer
	inc a
	cmp #CRYSTAL_PICTURE + 1
	bcc :+
	lda #0
:	sta e_animtimer
	jmp @end

@appears:
	stz e_frame
	PICTURE_CHANGED
	SHOW
	HOLD HOLD_ACROSS | HOLD_DOWN
	bra @counts

; State 0 or 1: it waits until there is a place to circle around
@other:	cmp #2
	bcs @seen_far
	lda #1
	sta e_state
	lda crystal_x
	ora crystal_x + 2
	beq @seen_far
	lda #10
	sta e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
@seen_far:
	jmp @seen
