; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 51
; NAME crow_with_skull
; BANK 2
; BETWEEN x=skullcrow_rest_x y=skullcrow_rest_y
; Crow that carries a skull (type 51), in the Sand Zone: it hovers with the skull (49) below it, and flies at him when it has lost the skull.
; The original's 0x4301B0.
; States: 0 waits until he is near, 1 hovers, 2 flies at him. e_ymark = the height it hovers at. e_timer2 = steps without a skull:
; the skull takes 1 off in each of its own.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "skullcrow_rest_x", 2
OWN "skullcrow_rest_y", 2
CROW_NEAR	= POS($28000)
CROW_SWINGS	= POS($A)
CROW_PULLS	= POS($10)
CROW_SINKS	= POS($20)		; when it is hit
CROW_FASTEST_X	= POS($400)
CROW_FASTEST_Y	= POS($200)
CROW_BACK	= POS($100)		; so fast it comes back from a wall
CROW_ALONE	= TIME(10)
CROW_FLAPS	= TIME(1)
CROW_BELOW	= POS($4000)		; with him further above it flies away from him, with him further below it glides
CROW_HURT	= 4			; the picture

; It looks at him, and goes on behind it with the pull to the side in A: `towards` when he is on the right, the opposite on the left, or 0 when
; he is at exactly its x
.macro CROW_LOOKS towards
	.local @near, @left, @right, @same, @known
	lda p_x + 1			; the second bytes decide, except within half a pixel
	cmp e_x + 1
	beq @near
	bmi @left
@right:	lda e_dir
	beq :+
	jsr @turns_right
:	lda #.loword(towards)
	bra @known
@near:	sep #$20
	lda p_x
	cmp e_x
	rep #$20
	beq @same
	bcs @right
@left:	lda e_dir
	dec a
	beq :+
	jsr @turns_left
:	lda #.loword(-(towards))
	bra @known
@same:	lda e_dir
	beq :+
	jsr @turns_right
:	lda #0
@known:
.endmacro

	ROUTINE crow_with_skull
	FLIES_BEGINS e_skullcrow_rest_x, e_skullcrow_rest_y
	lda e_state
	dec a
	bne @other_far
@hovers:
	lda p_x + 1			; it looks at him
	cmp e_x + 1
	beq @near_x
	bmi @he_is_left
@he_is_right:
	lda e_dir
	beq @swings
	jsr @turns_right
	bra @swings
@is_above:
	PUSH e_yspeed, CROW_SWINGS, CROW_FASTEST_Y
	bra @counts
@other_far:
	jmp @other
@near_x:
	sep #$20
	lda p_x
	cmp e_x
	rep #$20
	bcs @he_is_right
@he_is_left:
	lda e_dir
	dec a
	beq @swings
	jsr @turns_left
@swings:
	lda e_y				; it never comes 60 pixels away from its height, so the lower word says it all
	sec
	sbc e_ymark
	beq @counts
	bmi @is_above
	PUSH e_yspeed, -CROW_SWINGS, CROW_FASTEST_Y
@counts:
	lda e_timer2
	cmp #CROW_ALONE
	bpl @is_alone			; it may be below 0: the skull goes first
	inc e_timer2
@moves:	lda e_touch
	bne @touches
@goes:	MOVE_Y
@flaps:	lda e_frame			; pictures 0 and 1; 4 while it is hit
	lsr a
	ora e_shaking
	bne @hit
@wings:	lda e_animtimer
	inc a
	cmp #CROW_FLAPS + 1
	bcc @same
	stz e_animtimer
	lda e_frame
	eor #1
@shows:	sta e_frame
	PICTURE_IS_A
@end:	jmp @finish
@same:	sta e_animtimer
	jmp @finish
@touches:				; hovering: only a ceiling or a floor counts
	jsr @bounces_y
	bra @goes

@other:	bmi :+
	jmp @chases
:	jmp @waits
@is_alone:
	inc e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_touch
	beq :+
	jsr @bounces_y
:	jmp @flies			; it may glide at once

; While it shakes from a hit it shows picture 4, and 0 when that ends
@hit:	lda e_shaking
	beq @well_again
	lda e_frame
	cmp #CROW_HURT
	beq @end
	lda #CROW_HURT
	bra @shows
@well_again:
	stz e_frame
	PICTURE_CHANGED
	lda e_animtimer
	inc a
	cmp #CROW_FLAPS + 1
	bcc @same
	stz e_animtimer			; its picture stays 0: after 4 comes 5, and what is above 1 is 0
	jmp @finish

; A ceiling or a floor that it moves towards sends it back. Changes A
@bounces_y:
	lda e_yspeed
	bmi @rises
	beq @back
	lda e_touch
	bpl @back
	lda #.loword(-CROW_BACK)
	sta e_yspeed
@back:	rts
@rises:	lda e_touch
	and #TOUCH_UP
	beq @back
	lda #CROW_BACK
	sta e_yspeed
	rts

; It looks to the right, or to the left; its picture is worked out anew. @turns_left changes A
@turns_right:
	stz e_dir
	PICTURE_CHANGED
	rts
@turns_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	rts

; ---- At him ----
@chases:
	lda p_y + 1			; is he below it?
	cmp e_y + 1
	beq @level
	bpl @down
@up:	ldy #.loword(-CROW_PULLS)
	lda e_y				; far above it?
	sec
	sbc p_y
	tax
	lda e_y + 2
	sbc p_y + 2
	bne @flees
	cpx #CROW_BELOW + 1
	bcs @flees
	bra @comes
@level:	sep #$20
	lda p_y
	cmp e_y
	rep #$20
	bcc @up
	beq @just
@down:	ldy #CROW_PULLS
	bra @comes
@just:	ldy #0
	bra @comes
@flees:	CROW_LOOKS -CROW_PULLS
	bra @pulls_x
@comes:	CROW_LOOKS CROW_PULLS
@pulls_x:
	clc
	adc e_xspeed
	bmi :+
	cmp #CROW_FASTEST_X + 1
	bcc @x_known
	lda #CROW_FASTEST_X
	bra @x_known
:	cmp #.loword(-CROW_FASTEST_X)
	bcs @x_known
	lda #.loword(-CROW_FASTEST_X)
@x_known:
	sta e_xspeed
@pulls_y:				; Y = the pull up or down
	tya
	ldx e_shaking
	bne @sinks
@pulled:
	clc
	adc e_yspeed
	bmi :+
	cmp #CROW_FASTEST_Y + 1
	bcc @y_known
	lda #CROW_FASTEST_Y
	bra @y_known
:	cmp #.loword(-CROW_FASTEST_Y)
	bcs @y_known
	lda #.loword(-CROW_FASTEST_Y)
@y_known:
	sta e_yspeed
	lda e_touch
	bne @walls
@flies:	MOVE_X
	MOVE_Y
	lda p_y				; is he far below it now?
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bmi @no
	bne @glides
	cpx #CROW_BELOW + 1
	bcs @glides
@no:	jmp @flaps
; He is far below it: its wings stand still
@glides:
	lda e_shaking
	bne @no
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	jmp @finish

; Hit: it stops to the side and sinks
@sinks:	clc
	adc #CROW_SINKS
	stz e_xspeed
	jmp @pulled
; A wall that it moves towards sends it back. A = e_touch
@walls:	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq @across_known
	lda e_xspeed
	bmi @left
	beq @across_known
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @across_known
	lda #.loword(-CROW_BACK)
	sta e_xspeed
	bra @across_known
@left:	bit e_touch			; TOUCH_LEFT
	bvc @across_known
	lda #CROW_BACK
	sta e_xspeed
@across_known:
	jsr @bounces_y
	jmp @flies

; ---- It waits ----
@still:	jmp @finish
@waits:
	WITHIN e_x, p_x, CROW_NEAR, @still
	WITHIN e_y, p_y, CROW_NEAR, @still
	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #CROW_FASTEST_Y		; the original gives it 0x400 and limits it at once
	sta e_yspeed
	HOLD HOLD_DOWN
	stz new_x			; the skull finds its place by itself
	stz new_x + 2
	stz new_y
	stz new_y + 2
	NEW_PLAIN
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_SKULLHEAD, 0
	jmp @hovers
@finish:	FLIES_ENDS e_skullcrow_rest_x, e_skullcrow_rest_y, FREE
