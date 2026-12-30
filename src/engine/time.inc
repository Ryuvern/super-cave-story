; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The unit of positions and the steps of a second. Every number that depends on one of them is made here.
; The objects write the original's own numbers (1/512 pixel, 1/50 second) inside these macros, so another choice changes
; only this file. The rules: at 60 everything moves in every frame, and what counts, counts in five of
; six (unless_tick), so the original's counts stay as they are.

.ifndef UNIT
UNIT		= 512		; parts of a pixel in x and y
.endif
.ifndef STEPS
STEPS		= 50		; steps of the game in a second
.endif

PIXEL		= UNIT		; a whole number of pixels is written as 5 * PIXEL

; A number of the original -> the number for this build. The assembler takes everything up to the end of the line for n, so each number
; gets a name of its own first, and calculations use that name:
;	JUMP	= SPEED($5FF)
.define POS(n)		((n) * UNIT / 512)				; a distance
.if STEPS = 50
.define SPEED(n)	((n) * UNIT / 512)				; a distance for each step
.define ACCEL(n)	((n) * UNIT / 512)				; a change of speed for each step
.elseif STEPS = 60
.define SPEED(n)	(((n) * UNIT / 512 * 10 + 6) / 12)		; 5/6, rounded; for numbers above 0: a name = SPEED(n), then -name
.define ACCEL(n)	(((n) * UNIT / 512 * 50 + 36) / 72)		; 25/36
.else
.error "STEPS: 50 or 60"
.endif
.define TIME(n)		(n)						; counts, for counters behind unless_tick
.define FRAMES(n)	((n) * STEPS / 50)				; for counters that count in every frame, as those of the player do

; Goes to `where` in a frame that does not count. Once in a routine, around everything that counts. Changes A, Z, N.
.macro unless_tick where
	.if STEPS <> 50
	lda step50			; the platform's: 1 in five of six frames, else 0
	beq where
	.endif
.endmacro

; Numbers that belong together at 60: start speed of a jump with its gravity (LAUNCH_5FF_40), pull and limit of a swing (SWING_PULL_40_400,
; SWING_LIMIT_40_400), for all types
.include "numbers.inc"

.if UNIT = 512
UNIT_SHIFT	= 9
.elseif UNIT = 1024
UNIT_SHIFT	= 10
.else
.error "UNIT: the walls work in 16 bits, relative to the tile. 1/1024 is the finest that fits"
.endif

TILE		= 16 * PIXEL
TILE_SHIFT	= UNIT_SHIFT + 4

; The quick tests read x and y from their second byte on: 16 bits that reach over the largest room
MID		= UNIT / 256			; one pixel there
MID_TILE	= 16 * MID
MID_SHIFT	= TILE_SHIFT - 8
