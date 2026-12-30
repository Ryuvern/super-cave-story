; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The records of shots, trails, effects and rising numbers, as src/weapons/shot.inc and effects.inc have them. Those files and draw.inc give some things
; the same names, so nobody can include both. small_names.s includes them and this file, and does not assemble when something differs.
.ifndef SMALL_RECORDS
SMALL_RECORDS = 1
; Links are addresses in the window at $6000; the same place in bank $40 (effects) or $41 (shots, trails, numbers, stars) is $8000 further
FAR_BASE	= $8000
SH_NEXT		= 6
SH_X		= 12
SH_Y		= 16
SH_XSPEED	= 20
SH_YSPEED	= 22
SH_BITS		= 30
SH_CLOCKS	= $3F00		; in SH_BITS: its own clock at 60 steps, one of six bits, or none
SH_PICTURE	= 54
SHOT_HEAD_AT	= $7400		; the record in front of the first shot and behind the last one
FX_LINK		= 0		; the next one
FX_GO		= 2		; what that will do: FX_LAST and more = there is no next one
FX_X		= 6
FX_Y		= 10
FX_PICTURE	= 18
FX_TYPE		= 28
FX_LAST		= 22
NO_OWNER	= 0		; a rising number: handle of the object it rises from, 1 = Quote, 0 = free
NO_AGE		= 4
NO_UP		= 6		; how far it has risen, 1/512 pixels
NO_GLYPHS	= 8		; 5 bytes: 2 * the numbers of its sign and digits
NO_COUNT	= 14
NO_SIZE		= 64
NO_MOST		= 16
OWNER_QUOTE	= 1
.endif
