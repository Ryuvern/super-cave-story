; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 232
; NAME orangebell
; BANK 4
; BETWEEN x=bell_rest_x y=bell_rest_y
; Orangebell (type 232, two in the Plantation, room 56), the large bat: it flies from wall to wall in waves, and eight small ones (233) swarm around
; it. The original's 0x4536F0.
; States: 0 makes its young, 1 flies. e_ymark = the height around which it swings.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "bell_babies_x", 2		; at 60 steps: from where it is shown to where its babies see it, which act before the walls push it
OWN "bell_babies_y", 2
OWN "bell_rest_x", 2
OWN "bell_rest_y", 2
.assert r_bell_babies_x = r_own && r_bell_babies_y = r_own_2, error, "233_orangebell_baby.inc reads them (MOTHER_MORE_X)"
BELL_BABIES	= 8
BELL_SIDEWAYS	= POS($100)
BELL_FASTEST	= POS($200)
BELL_PULL	= POS(8)
BELL_PICTURE	= TIME(6)

; It flies on by one step: turns round at walls, goes on across, and swings around e_ymark. The limit is asked for only on the side that the pull
; goes to. Changes A
.macro BELL_FLIES
	.local @side, @left, @up_down, @same, @above, @below, @rises, @y, @done
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq @side
	jsr bell_wall
@side:	lda e_dir
	cmp #DIR_LEFT
	beq @left
	lda #BELL_SIDEWAYS
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcc @up_down
	inc e_x + 2
	bra @up_down
@left:	lda #.loword(-BELL_SIDEWAYS)
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @up_down
	dec e_x + 2
@up_down:
	lda e_y + 1
	cmp e_ymark + 1
	beq @same
	bmi @above
@below:	lda e_yspeed
	sec
	sbc #BELL_PULL
	bpl @y
	cmp #.loword(-BELL_FASTEST)
	bcs @rises
	lda #.loword(-BELL_FASTEST)
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @done
	dec e_y + 2
	bra @done
@same:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcs @below
@above:	lda e_yspeed
	clc
	adc #BELL_PULL
	bmi @rises
	cmp #BELL_FASTEST + 1
	bcc @y
	lda #BELL_FASTEST
@y:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcc @done
	inc e_y + 2
@done:
.endmacro

	ROUTINE orangebell
	FLIES_BEGINS e_bell_rest_x, e_bell_rest_y
	lda e_state
	bne @flies
	jmp @first
@flies:
	BELL_FLIES
	lda e_animtimer
	inc a
	cmp #BELL_PICTURE
	bcs @picture
	sta e_animtimer
	jmp @end
@picture:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
@end:
	.if STEPS = 50
	NEXT_OBJECT
	.else				; FLIES_ENDS, with the place before the walls for the babies
	OUT_OF_SIGHT @later
	lda e_x
	sta e_bell_babies_x
	lda e_y
	sta e_bell_babies_y
	WALLS_HERE
	WAY_SHOWN e_bell_rest_x, e_bell_rest_y
	lda e_bell_babies_x
	sec
	sbc e_x
	sta e_bell_babies_x
	lda e_bell_babies_y
	sec
	sbc e_y
	sta e_bell_babies_y
	NEXT_OBJECT
@later:	stz e_bell_babies_x		; the engine's second walk pushes it, after them
	stz e_bell_babies_y
	jmp walls_later
	.endif

@first:	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #BELL_FASTEST
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #BELL_BABIES
	sta o_1
	NEW_HERE			; all of them exactly on it
	stz new_xspeed
	stz new_yspeed
	lda e_dir
	sta new_dir
	THIS_HANDLE
	stx new_parent
@baby:	MAKE TYPE_ORANGEBELL_BABY
	dec o_1
	bne @baby
	jmp @flies

; bell_wall: it touches a wall, and turns round at the one that it flew against, not at the one that it looks at. Changes A
bell_wall:
	lda e_xspeed
	beq @no
	bmi @was_left
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @no
	lda #DIR_LEFT
	bra @turns
@was_left:
	bit e_touch			; TOUCH_LEFT
	bvc @no
	lda #DIR_RIGHT
@turns:	sta e_dir
	PICTURE_CHANGED
@no:	rts
