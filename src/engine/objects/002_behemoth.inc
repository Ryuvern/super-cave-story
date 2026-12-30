; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 2
; NAME behemoth
; BANK 1
; The behemoth (type 2) of the Egg Corridor, large and slow: it walks from wall to wall (state 0). A hit stops it (1), and if it is hit again just
; when that is over, it runs in a rage (2), stamps smoke out of the floor and hurts with 5 instead of 1. The original's 0x426AF0.
; e_timer2 = steps in states 1 and 2. e_behemoth_goes = 1: it is in state 0, walks already, and has one of its four pictures of walking.
.include "shared_walk.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
.include "shared_gaudi.inc"
OWN_FIELDS
OWN "behemoth_goes", 2
OWN "behemoth_slopes", 2	; for FALL_NOTED
BEHEMOTH_WALKS	= SPEED($100)
BEHEMOTH_RUNS	= SPEED($400)
BEHEMOTH_STEP	= TIME(8)
BEHEMOTH_STAMP	= TIME(5)
BEHEMOTH_STOPS	= TIME(40)
BEHEMOTH_RAGES	= TIME(200)

; It moves across to its side with that speed, which a wall may have taken away. Changes A
.macro BEHEMOTH_GOES speed
	.local @left, @done
	lda e_dir
	bne @left
	lda #speed
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcc @done
	inc e_x + 2
	bra @done
@left:	lda #.loword(-(speed))
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @done
	dec e_x + 2
@done:
.endmacro

; What is seldom stands before the routine, so that its first lines reach it with a short branch
; It touches a wall, A = the bits of e_touch for left and right: it turns away from it
behemoth_wall:
	and #TOUCH_LEFT			; both: the left one counts
	beq :+
	lda #DIR_RIGHT
	bra behemoth_turns
:	lda #DIR_LEFT
; It looks to the side A, unless it does so already
behemoth_turns:
	cmp e_dir
	beq behemoth_state
	sta e_dir
	PICTURE_CHANGED
	bra behemoth_state
; e_behemoth_goes is 0: it is hit or in its rage, or this is its first step of walking
behemoth_other:
	lda e_state
	jne behemoth_hit
	inc e_behemoth_goes
	WALK_BEGINS
	lda e_frame			; a picture of the other states?
	cmp #4
	jcc behemoth_walks
	stz e_frame
	PICTURE_CHANGED
	jmp behemoth_walks
; It shakes from a hit while it walks: it stops, and its count of steps begins
behemoth_struck:
	stz e_timer2
	stz e_behemoth_goes
	lda #1
	sta e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	jmp behemoth_falls
; The next of its four pictures of walking
behemoth_step:
	stz e_animtimer
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_CHANGED
	bra behemoth_look

	ROUTINE behemoth
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne behemoth_wall
; No wall, or it has turned away from it
behemoth_state:
	lda e_behemoth_goes		; so it is in state 0
	beq behemoth_other
; State 0, most of its steps: it walks, and takes a step with each new picture
behemoth_walks:
	BEHEMOTH_GOES BEHEMOTH_WALKS
	unless_tick behemoth_look
	lda e_animtimer
	inc a
	cmp #BEHEMOTH_STEP + 1
	bcs behemoth_step
	sta e_animtimer
; Is it hit just now?
behemoth_look:
	lda e_shaking
	bne behemoth_struck
; Every state ends here
behemoth_falls:
	FALL_NOTED ACCEL($40), SPEED($5FF), e_behemoth_slopes
; A = e_state, 1 or 2. In state 1 it slides to a stop, and behind 40 steps the hits of the last moment decide
behemoth_hit:
	dec a
	jne behemoth_rage
	SLIDES SLIDES_7_LOSES, SLIDES_7_ROUNDS
	unless_tick behemoth_on
	lda e_timer2
	inc a
	sta e_timer2
	cmp #BEHEMOTH_STOPS + 1
	bcc behemoth_on
	stz e_animtimer
	lda e_shaking			; is it hit again?
	beq behemoth_calm
	stz e_timer2
	lda #2
	sta e_state
	lda #6
	sta e_frame
	PICTURE_CHANGED
	lda #5
	sta e_damage
	WALK_BEGINS
	bra behemoth_on
; Nobody has hit it again: it walks on
behemoth_calm:
	stz e_state
; State 1 ends here: it goes on by the speed that it still has
behemoth_on:
	MOVE_X
	jmp behemoth_falls

; State 2: it runs to its side, and turns round at walls as ever; after 200 steps it walks again
behemoth_rage:
	lda #BEHEMOTH_RUNS
	ldx e_dir
	beq :+
	lda #.loword(-BEHEMOTH_RUNS)
:	sta e_xspeed
	unless_tick behemoth_rages
	lda e_timer2
	inc a
	sta e_timer2
	cmp #BEHEMOTH_RAGES + 1
	bcc :+
	stz e_state
	lda #1
	sta e_damage
:	lda e_animtimer
	inc a
	cmp #BEHEMOTH_STAMP + 1
	bcs behemoth_stamp
	sta e_animtimer
; State 2 ends here: it goes on by its speed
behemoth_rages:
	MOVE_X
	jmp behemoth_falls
; The next picture, 5 and 6 in turn. With each second one it stamps: the ground shakes, and smoke comes up from under its foot
behemoth_stamp:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #7
	bcc behemoth_foot
	QUAKE TIME(8)			; every second time
	SOUND SOUND_QUAKE
	NEW_BESIDE 0, POS($600)
	NEW_PLAIN
	MAKE TYPE_CLOUD
	lda #5
; A = the next picture
behemoth_foot:
	sta e_frame
	PICTURE_CHANGED
	jmp behemoth_rages
