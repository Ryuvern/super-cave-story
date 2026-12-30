; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 83
; NAME igor_in_scenes
; BANK 1
; Igor in the scenes of the Egg Corridor (type 83): he stands and pants (0, 1), walks (2, 3) and strikes (4 to 6) when a script says so. In state 7 he
; stands again, and slides on when he was walking. The original's 0x437D90.
; Pictures: 0, 1 standing, 2 to 5 walking, 6 his fist is up, 7 the blow. scene_igor_slopes: for FALL_NOTED.
.include "shared_igor.inc"
OWN_FIELDS
OWN "scene_igor_slopes", 2

	ROUTINE igor_in_scenes
	lda e_state
	dec a
	jne @other
@stands:
	unless_tick @on
	PICTURES 5, 0, 1
	lda e_frame			; after state 7 he may still show a picture of the walk
	cmp #2
	bcc @on
	PICTURE 0
@on:	lda e_xspeed			; a script may stop him while he walks (state 7): then he slides on, as in the original
	jne @moves
@falls:	FALL_NOTED ACCEL($40), SPEED($5FF), e_scene_igor_slopes
@moves:	MOVE_X
	jmp @falls

@other:	bmi @begins
	cmp #2
	beq @walks
	bcc @sets_out
	cmp #4
	jeq @lifts
	jcc @raises
	cmp #6
	beq @again
	jcc @blow
	jmp @on
@begins:
	lda #1
	sta e_state
	stz e_xspeed
	stz e_animtimer
	PICTURE 0
	WALK_ENDS
	jmp @stands
@again:	lda #1
	sta e_state
	jmp @on
@sets_out:
	lda #3
	sta e_state
	stz e_animtimer
	PICTURE 2
	WALK_BEGINS
@walks:	AHEAD_AT SPEED($200)
	unless_tick @goes
	PICTURES 3, 2, 5
@goes:	jmp @moves
@raises:
	lda #5
	sta e_state
	stz e_xspeed
	stz e_timer
	PICTURE 6
	WALK_ENDS
@lifts:	unless_tick @waits
	inc e_timer
	lda e_timer
	cmp #TIME(10) + 1
	bcc @waits
	lda #6
	sta e_state
	stz e_timer
	PICTURE 7
	SOUND SOUND_SMALL_CRASH
@waits:	jmp @on
@blow:	unless_tick @waits
	inc e_timer
	lda e_timer
	cmp #TIME(8) + 1
	bcc @waits
	stz e_state
	PICTURE 0
	bra @waits
