; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 316 318
; NAME beaten
; BANK 7
; SPRITES 437 445
; Bute (type 316) and mesa (type 318), beaten: what 309, 310, 311 and 317 become. It is thrown back, slides, and dies after a second, with the experience
; of what it was. The original's 0x4664B0 and 0x466B80, two routines that differ in their numbers alone.
; States: 0 new, 1 in the air, 2 it slides. e_timer = steps in state 2.
BEATEN_JUMP	= LAUNCH_200_20
BEATEN_FALL	= ACCEL($20)
BEATEN_FASTEST	= SPEED($5FF)
BEATEN_BUTE	= SPEED($100)
BEATEN_MESA	= SPEED($40)
BEATEN_SLIDES	= TIME(50)
.if STEPS = 50
BEATEN_BRAKE	= (65536 + 8) / 9	; what is lost in each step, in 1/65536: 1/9
.else
BEATEN_BRAKE	= 6127			; 1 - (8/9)^(5/6)
.endif

.include "shared_held.inc"

	ROUTINE beaten
	lda e_state
	cmp #2
	beq @slides
	jmp @flies
@slides:
	lda e_xspeed
	beq @counts
	bmi @back
	dec a
	sta FACTOR_1
	lda #BEATEN_BRAKE
	sta FACTOR_2
	lda e_xspeed
	clc
	sbc PRODUCT + 2
	bra @slower
@back:	eor #$FFFF
	sta FACTOR_1
	lda #BEATEN_BRAKE
	sta FACTOR_2
	lda e_xspeed
	sec
	adc PRODUCT + 2
@slower:
	sta e_xspeed
	bne @counts
	HOLD 0
	bra @counts
@none:	jmp @falls
@counts:
	unless_tick @none
	lda e_timer
	inc a
	sta e_timer
	cmp #BEATEN_SLIDES + 1
	bcc :+
	jmp @dies
:
	lda e_animtimer			; pictures 1 and 2, four steps each
	inc a
	cmp #TIME(4)
	bcc @picture_kept
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #1
:	sta e_frame
	PICTURE_CHANGED
	HOLD_UNLESS_STOPPED		; or the floor has ended under it
	lda #0
@picture_kept:
	sta e_animtimer
; The end of nearly every step: it falls, and goes on across by its speed
@falls:	FALL BEATEN_FALL, BEATEN_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT

; Not state 2
@flies:	dec a
	bpl :+
	jmp @first
:	bne @on				; no state of its own
	bit e_touch
	bmi @lands
@on:	HOLD_UNLESS_STOPPED		; it is short in the air, and may be thrown against a wall and over it
	jmp @falls
@lands:
	lda #2				; it lands
	sta e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer
	HOLD_UNLESS_STOPPED
	jmp @falls
; State 0: a hop away from where it looks, with the sprite and the sound of what it was
@first:	lda #1
	sta e_state
	stz e_frame
	stz e_damage
	lda #.loword(-BEATEN_JUMP)
	sta e_yspeed
	lda e_type
	cmp #TYPE_BEATEN_MESA
	beq @mesa
	BITS_OFF BIT_SHOOTABLE | BIT_NO_WALLS
	SPRITE 437
	SOUND SOUND_SQUEAK
	lda #BEATEN_BUTE
	bra @thrown
@mesa:	BITS_OFF BIT_SHOOTABLE | BIT_NO_WALLS | BIT_SOFT
	SPRITE 445
	SOUND SOUND_GROWL
	lda #BEATEN_MESA
@thrown:
	ldx e_dir			; away from where it looks
	dex
	beq :+
	eor #$FFFF
	inc a
:	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls
; Its last step: it moves once more, and dies as if a shot had killed it
@dies:	FALL BEATEN_FALL, BEATEN_FASTEST
	MOVE_X
	KILLED
	NEXT_OBJECT
