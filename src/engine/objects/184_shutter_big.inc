; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 184
; NAME shutter_big
; BANK 2
; Large shutter before the Core (type 184, room 47): scripts let it move (state 10), stop it (1) and let it raise dust (20). The original's
; 0x44C7A0.
; States: 0 puts it in its place, 1 rests, 10 begins to move, 11 moves in its direction and lets the room shake, 20 dust, and it rests again.
.include "shared_draw.inc"
.include "shared_shutter.inc"
SHUTTER_PICTURE	= TIME(10)
OWN_FIELDS
OWN "shutter_big_held", 2

	ROUTINE shutter_big
	unless_tick @end
	lda e_state
	dec a
	bne @other
	SHUTTER_RESTS
; Its four pictures in turn, in every state
@animates:
	lda e_animtimer
	inc a
	cmp #SHUTTER_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #4
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@end:	NEXT_OBJECT
@first:	SHUTTER_TO e_x, 8		; the map holds it half a tile too far to the left and too high
	SHUTTER_TO e_y, 8
	inc e_state
	bra @animates

@other:	bmi @first
	cmp #10 - 1
	bne :+
	jmp @begins
:	cmp #11 - 1
	bne :+
	jmp @moves
:	cmp #20 - 1
	bne @animates
	NEW_HERE			; dust from below it
	SHUTTER_TO new_y, 16
	DUST 4
	DUST_SPEEDS
	NEW_SPREAD new_x, e_x, 12
	DUST_ENDS
	lda #1
	sta e_state
	jmp @animates
@begins:
	SHUTTER_BEGINS
	lda #1
	sta e_frame
	PICTURE_CHANGED
; A sound with every eighth step, and the room shakes as long as it moves
@moves:	SHUTTER_MOVES
	lda e_timer
	inc a
	sta e_timer
	and #8 - 1			; TIME(8)
	bne :+
	SOUND SOUND_QUAKE
:	QUAKE 20
	jmp @animates
