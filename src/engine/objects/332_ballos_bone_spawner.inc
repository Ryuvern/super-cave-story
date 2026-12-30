; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 332
; NAME ballos_bone_spawner
; BANK 7
; It runs along the floor or the ceiling, away from where Ballos the man (340) or the boss Ballos (src/bosses/9_ballos.inc) has hit it, and throws a bone
; (331) every 6 steps until it meets a wall (type 332). The original's 0x468F50. Sounds: 44 when it starts, 12 with each bone. States: 0 new, 1 runs.
; e_timer = its steps, e_timer2 = steps until the next bone, less 1.
.include "shared_moves.inc"
OWN_FIELDS
OWN "bones_known", 2			; not 0: e_timer2 counts
BONES_RUNS	= SPEED($400)
BONES_TURNS	= TIME(1)
BONES_EVERY	= TIME(6)
BONES_TOUCHES	= TOUCH_LEFT | TOUCH_RIGHT

	ROUTINE ballos_bone_spawner
	lda e_state
	beq @first
@runs:	unless_tick @moves
	lda e_animtimer
	inc a
	cmp #BONES_TURNS + 1
	bcc @same
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
	inc e_timer
	dec e_timer2
	bmi @asks
@moves:	lda e_touch
	and #BONES_TOUCHES
	bne @gone
	MOVE_X
	NEXT_OBJECT
@gone:	OBJECT_ENDS
@soon:	stz e_timer2
@to_moves:
	bra @moves

; State 0: its speed, to the side that it looks to
@first:	inc e_state
	SOUND SOUND_BLAST
	HOLD HOLD_ACROSS
	lda #BONES_RUNS
	ldx e_dir
	dex				; DIR_LEFT
	bne :+
	lda #.loword(-BONES_RUNS)
:	sta e_xspeed
	jmp @runs

; Is it time for a bone? The first time it looks where in the 6 steps it is, then it knows
@asks:	lda e_bones_known
	beq @looks
	lda #BONES_EVERY - 1
	sta e_timer2
	bra @throws
@looks:	inc e_bones_known
	lda e_timer
	ldx #BONES_EVERY
	jsr divide
	dey
	bmi @soon			; the next step
	sty e_timer2			; 0: now, and again in 6 steps
	lda #BONES_EVERY - 1
	sec
	sbc e_timer2
	sta e_timer2
	tya
	bne @to_moves
@throws:
	NEW_HERE
	NEW_PLAIN
	lda #.loword(-LAUNCH_400_40)
	sta new_yspeed
	ldx #4				; it flies the way that this one runs, half a pixel to 2 pixels a step
	ldy #16
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldx #.loword(-16)
	ldy #.loword(-4)
:	jsr random_between
	.repeat 6
	asl a
	.endrepeat
	SPEED_IS_A
	sta new_xspeed
	MAKE TYPE_BALLOS_BONE
	SOUND SOUND_BREAK
	jmp @moves
