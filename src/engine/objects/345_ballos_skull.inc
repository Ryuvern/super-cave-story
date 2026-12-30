; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 345
; NAME ballos_skull
; BANK 7
; BETWEEN x=skull_rest_x y=skull_rest_y
; A skull that falls from the ceiling in the fight with the boss Ballos (type 345), when he rolls along it (342 makes it), with a trail of smoke. States:
; 0 new; 100 it falls; from 128 pixels below the top of the room on the walls count for it, and it bounces off the floor with a quake; 110 it falls out of
; the room. The original's 0x46BF00. Sound: 12. e_timer = its steps, for the smoke.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "skull_rest_x", 2
OWN "skull_rest_y", 2
OWN "skull_walls", 2			; not 0: walls count for it, as BIT_NO_WALLS says in the original
FALLEN_SKULL_FALL	= POS($40)
FALLEN_SKULL_FASTEST	= POS($700)
FALLEN_SKULL_WALLS	= POS($10000) / 256	; half pixels
FALLEN_SKULL_TURNS	= TIME(8)

	ROUTINE ballos_skull
	FLIES_BEGINS e_skull_rest_x, e_skull_rest_y
	lda e_state
	cmp #100
	jne @others
@falls:	bit e_touch
	jmi @floor			; TOUCH_FLOOR
	.if STEPS = 50
	lda e_bits
	and #BIT_NO_WALLS
	jne @above
	.else
	lda e_skull_walls
	jeq @above
	.endif
@high:	lda e_timer			; smoke in two of four steps
	inc a
	sta e_timer
	dec a
	and #2
	jne @smokes
@falls_on:
	lda e_yspeed
	clc
	adc #FALLEN_SKULL_FALL
@moves:	cmp #FALLEN_SKULL_FASTEST + 1
	bmi :+
	lda #FALLEN_SKULL_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
@turns:
	lda e_animtimer
	inc a
	cmp #FALLEN_SKULL_TURNS + 1
	bcs @next
	sta e_animtimer
@end:	jmp @finish
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
	jmp @finish
; A cloud where it is now
@smokes:
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_CLOUD
	jmp @falls_on

; No wall counts for it yet: from 128 pixels below the top of the room on they do, just below it to 1/512 pixel
@above:	lda e_y + 1
	cmp #FALLEN_SKULL_WALLS
	jmi @high
	bne :+
	lda e_y
	and #$00FF
	jeq @high
:	BITS_OFF BIT_NO_WALLS
	inc e_skull_walls
	jmp @high

@others:
	cmp #110
	beq @leaves
	cmp #0
	beq @first
	jmp @turns
; State 110: it falls on until it is 32 pixels below the room
@leaves:
	lda map_height
	asl a
	asl a
	asl a
	asl a
	asl a
	adc #POS($4000) / 256
	cmp e_y + 1
	bcc @out			; 32 pixels below the room
	bne :+
	lda e_y
	and #$00FF
	bne @out
:	lda e_yspeed
	clc
	adc #FALLEN_SKULL_FALL
	sta e_yspeed
	MOVE_BY_A e_y
	jmp @turns
@out:	OBJECT_ENDS

; State 0: it begins to fall, with one of its pictures by chance
@first:	lda #100
	sta e_state
	.if STEPS <> 50
	lda e_bits			; no other bit stands there yet: walls count for it from the first step on
	and #BIT_NO_WALLS
	bne :+
	inc e_skull_walls
:	.endif
	HOLD HOLD_DOWN
	lda #17
	jsr random_below
	and #3
	sta e_frame
	PICTURE_CHANGED
	jmp @falls

; It is on the floor: up again, with a quake, and no wall holds it any more
@floor:
	lda e_timer
	inc a
	sta e_timer
	dec a
	and #2
	beq @bounces
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_CLOUD
@bounces:
	lda #.loword(-POS($200))
	sta e_yspeed
	lda #110
	sta e_state
	HOLD HOLD_DOWN
	BITS_ON BIT_NO_WALLS
	stz e_skull_walls
	QUAKE TIME(10)
	SOUND SOUND_BREAK
	lda #4
	sta o_1
@cloud:	NEW_BESIDE 0, POS($2000)	; four clouds from below it
	NEW_PLAIN
	ldx #.loword(-$600)
	ldy #0
	jsr random_between
	SPEED_IS_A
	sta new_yspeed
	ldx #.loword(-$155)
	ldy #$155
	jsr random_between
	SPEED_IS_A
	sta new_xspeed
	lda #25				; random(-12, 12) pixels beside it
	jsr random_below
	sec
	sbc #12
	bpl :+
	dec new_x + 2
:	xba
	and #$FF00
	asl a
	clc
	adc new_x
	sta new_x
	bcc :+
	inc new_x + 2
:	MAKE TYPE_CLOUD
	dec o_1
	jne @cloud
	lda e_yspeed
	MOVE_BY_A e_y
	jmp @turns
@finish:
	.if STEPS <> 50
	lda e_skull_walls
	jeq @shown
	.endif
	FLIES_ENDS e_skull_rest_x, e_skull_rest_y, FREE, @shown
