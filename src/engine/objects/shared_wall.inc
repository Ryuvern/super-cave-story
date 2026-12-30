; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Who flies or falls to the side and meets a wall stands still there, though it keeps its speed: HOLD_ACROSS goes as long as the wall stands in its
; way, or it shakes against that wall when the camera moves. For the critters (5, 24, 28, 64, 203, 241), the bat 26 and the jelly (95).
.if .not .definedmacro(WALL_HOLDS)
.include "shared_moves.inc"

; WALL_HOLDS: behind `lda e_touch`, `ora e_own` and a branch when that is not 0: free movement pays 5 cycles for the `ora`. e_own (2 bytes) = not 0
; while a wall, or a floor with `floor` = TOUCH_FLOOR, stops it; whoever takes HOLD away or gives it anew sets it to 0. Changes A, X
.macro WALL_HOLDS floor
	.local @free, @done
	lda e_touch
	.ifnblank floor
	and #TOUCH_LEFT | TOUCH_RIGHT | floor
	beq @free
	sta e_own
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq @done
	.else
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq @free
	sta e_own
	.endif
	HOLD_ACROSS_ENDS
	bra @done
@free:	lda e_own
	beq @done
	stz e_own
	HOLD_ON HOLD_ACROSS | HOLD_DOWN
@done:
.endmacro
.endif
