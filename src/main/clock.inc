; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The clock of a frame: may something that can wait still begin?
; The platform counts sh_clock up when the frame has used so much time, and sets it back to 0 when the SA-1's frame begins. The limits are the lines
; CLOCK_LINE_1 to CLOCK_LINE_3 (platform.inc): behind them only the thing itself and what always comes after it still fit.
; CLOCK_STANDS: the comparison build (STEPS = 50, src/join/build.sh). Nothing waits there: its frames are longer than the game's, without pools and
; resting, and a fade that comes a step later lets a script go on a step later than the original's.
.ifndef CLOCK_INC
CLOCK_INC = 1
.ifndef sh_clock
.global sh_clock
.endif
CLOCK_FADE	= 1		; 101,800 SA-1 cycles are used: no fade step begins
CLOCK_LINE	= 2		; 103,000: no whole line of text
CLOCK_SAVE	= 3		; 115,400: no step of saving

; UNLESS_LATE limit, where: goes to `where` when it is too late for this. 10 cycles when there is time. A16, DB = 0, any D. Changes A
.macro UNLESS_LATE limit, where
	.ifndef CLOCK_STANDS
	lda a:sh_clock
	cmp #limit
	bcs where
	.endif
.endmacro
.endif
