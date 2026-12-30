; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The bosses' code has a bank of its own (boss_bank.py). What the engine's step calls of it stands here, in the engine's bank:
; a room without a boss does not leave it.
.include "engine.inc"
.include "names.inc"
.import boss_there, boss_step_here, boss_after_here
.segment "ENGINE"

; step_boss: a step of the room's boss (0x473000). NEAR, D = 0, leaves D = 0. A, X, Y are lost, and with a boss everything that he moves changes.
; 7 cycles and its return in a room with no boss
step_boss:
	lda boss_there
	bne :+
	rts
:	jsl far_boss_step
	rts

; boss_after: behind the second walk: Quote against the boss's parts, the parts against the walls, and the place that the camera follows. NEAR, D = 0,
; leaves D = 0. A, X, Y are lost. 7 cycles and its return in a room with no boss
boss_after:
	lda boss_there
	bne :+
	rts
:	jsl far_boss_after
	rts

.segment "BOSSES"
; Inside his bank: the way in from the two above, far, D = 0 and all else as there. boss_bank.py has given the bosses' own routines the names with _here
far_boss_step:
	jsr boss_step_here
	rtl
far_boss_after:
	jsr boss_after_here
	rtl
