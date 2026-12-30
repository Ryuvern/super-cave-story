; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 109
; NAME malco_broken
; BANK 7
; Malco after his fight with Balrog (type 109): he blinks, and looks at Quote when he is near. The original's 0x43C610. Where: the Power Room, and a
; scene of the ending.
; States: 0 new, 1 stands, 2 eyes shut, 10 is pulled out of the ground, with sound 12 and dust, then 0.
.include "shared_people.inc"
.include "shared_draw.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
MALCO_FALL	= ACCEL($40)
MALCO_FASTEST	= SPEED($5FF)
MALCO_SHUT	= TIME(8)
MALCO_SEES	= POS($4000)
MALCO_SEES_DOWN	= POS($2000)

	ROUTINE malco_broken
	lda e_state
	dec a
	jne @other
@open:	unless_tick @looks
	CHANCE 120, 10, @to_shut
@looks:	WITHIN e_x, p_x, MALCO_SEES, @stands
	jmp	@beside
@to_shut:
	jmp @shuts
@stands:
	FALL_AND_HOLD MALCO_FALL, MALCO_FASTEST
	NEXT_OBJECT
@beside:
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, MALCO_SEES_DOWN, MALCO_SEES, @no
	FACE_PLAYER
@no:	jmp @stands
; Here A = the state less 1
@other:	bpl @busy
	dec e_timer			; its first step, or pulled out just now
	beq :+
	inc e_state
:	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @open
@shuts:	EYES_SHUT 2
	jmp @looks
@busy:	dec a
	bne @rare
	EYES_OPEN 1, MALCO_SHUT, @on
@on:	jmp @stands
@rare:	cmp #10 - 2
	bne @on
	stz e_state
	SOUND SOUND_BREAK
	NEW_HERE
	DUST 8
	DUST_SPEEDS
	DUST_ENDS
	jmp @stands
