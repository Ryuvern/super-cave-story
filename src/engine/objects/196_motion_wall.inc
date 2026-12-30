; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 196
; NAME motion_wall
; BANK 5
; A piece of the rock above or below the Ironhead's stream (type 196, room 31): it rushes past to the left and comes back in front. The original's
; 0x44DF60.
; Its row of rocks comes from its direction, which the map gives. 22 of them are in the room in the original. In the game the
; background draws the rock (src/backgrounds/backgrounds.s), and each of these ends in its first step; the comparison build moves them.
WALL_RUSHES	= SPEED($C00)		; whole half pixels: the lowest byte of x never changes
WALL_LAST	= POS($26000)
WALL_BACK	= POS($2C000)
.assert WALL_RUSHES .mod 256 = 0, error, "The wall moves by whole half pixels"

	OWN_FIELDS
	OWN "wall_rushes", 2		; behind its first step

	ROUTINE motion_wall
	lda e_wall_rushes
	beq @first
@moves:	lda e_x + 1
	sec
	sbc #WALL_RUSHES / 256
	cmp #WALL_LAST / 256
	bcc @back
	beq @close
@goes:	sta e_x + 1
	NEXT_OBJECT
@close:	ldx e_x - 1			; just there: its lowest byte says whether it is past
	cpx #$0100
	bcs @goes
@back:	adc #WALL_BACK / 256		; the carry is clear
	sta e_x + 1
	NEXT_OBJECT
@first:
.ifdef POOLS				; in the game the background draws the rock
	OBJECT_ENDS
.else
	inc e_wall_rushes
	HOLD HOLD_ACROSS
	bra @moves
.endif
