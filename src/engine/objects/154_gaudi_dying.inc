; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 154
; NAME gaudi_dying
; BANK 4
; Dying gaudi (type 154): what 153, 155 and 173 become when they are beaten: it is thrown back, slides, and dies after a second. The original's
; 0x446500.
; States: 0 new, 1 is thrown back, 2 slides. e_timer = steps that it has slid.
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_gaudi.inc"
DYING_FALL	= ACCEL($20)
DYING_FASTEST	= SPEED($5FF)
DYING_BACK	= SPEED($100)
DYING_SLIDES	= TIME(50)
DYING_PICTURE	= TIME(3)
DYING_SPRITE	= 287			; that of 153: the flying and the armored one have another

	ROUTINE gaudi_dying
	lda e_state
	cmp #2
	FAR_BNE @others
	SLIDES SLIDES_8_LOSES, SLIDES_8_ROUNDS
	unless_tick @falls
	lda e_timer
	inc a
	cmp #DYING_SLIDES + 1
	FAR_BCS @dies
	sta e_timer
	lda e_animtimer
	inc a
	cmp #DYING_PICTURE + 1
	bcc @same
	ldx #10
	lda e_frame
	cmp #10
	bne :+
	inx
:	stx e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@falls:	FALL_HOLDS DYING_FALL, DYING_FASTEST
	MOVE_X
	NEXT_OBJECT
@dies:	KILLED				; with the experience of what it was
	jmp @falls

@others:
	dec a
	bmi @first
	FAR_BNE @falls			; no state of its own
	bit e_touch
	FAR_BPL @falls
	lda #10
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer
	lda #2
	sta e_state
	jmp @falls
@first:	SPRITE DYING_SPRITE
	BITS_OFF BIT_SHOOTABLE | BIT_NO_WALLS
	stz e_damage
	lda #1
	sta e_state
	lda #9
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-LAUNCH_200_20)
	sta e_yspeed
	ldx #DYING_BACK
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	ldx #.loword(-DYING_BACK)
:	stx e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_SMALL_HURT
	jmp @falls
