; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The records of effects, trails and rising numbers.
.ifndef EFFECTS_INC
EFFECTS_INC = 1
FX_SIZE		= 32
FX_FAR		= $40E000		; block 7
FX_BLOCK	= 7
FX_AT		= WINDOW_OF(FX_FAR)
TRAIL_FAR	= $41E000 + TRAIL_AT - WINDOW	; in the block of the shots, SLOT_SIZE apart

.macro FX name, size
	name = FX_FIELD
	FX_FIELD .set FX_FIELD + (size)
.endmacro
FX_FIELD .set 0
FX f_link, 2		; address of the next one in the window
FX f_go, 2		; what it does: 2 * FXA_...
FX f_wait, 2		; steps to its next picture
FX f_x, 4
FX f_y, 4
FX f_xspeed, 2
FX f_yspeed, 2
FX f_picture, 2		; 0 = nothing to see
FX f_left, 2		; pictures that are left, this one included
FX f_steps, 2		; steps for each picture
FX f_timer, 2		; steps it is here, or what its fall adds to its speed
FX f_dir, 2		; the original's number, which is not a direction for all
FX f_type, 2
FX f_prev, 2
.assert FX_FIELD <= FX_SIZE, error

.enum
	FXA_FIRST
	FXA_STANDS		; only pictures
	FXA_MOVES		; and a speed
	FXA_FALLS		; and one that grows
	FXA_RISES		; words that rise and blink
	FXA_SPINS
	FXA_BUMPS
	FXA_STAYS
	FXA_PUSH
	FXA_MOVES_X		; as FXA_MOVES, but only to the side
	FXA_MOVES_Y		; only up or down
	FXA_END
	FXA_TRAILS_END
.endenum

; Rising numbers, 16 of them
N_OWNER		= 0		; handle, NUMBER_PLAYER, 0 = free
N_VALUE		= 2		; negative: damage
N_AGE		= 4
N_UP		= 6		; how far above, UNIT parts
N_GLYPHS	= 8		; for the picture, 5 bytes: 2 * the glyphs of the sign and of up to four digits
N_CELLS		= 14		; and how many of them
NUMBER_SIZE	= SLOT_SIZE	; from one to the next
GLYPH_MINUS	= 0		; a sign, then its ten digits (src/sprites/small.py)
GLYPH_PLUS	= 11
.endif
