; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A bank of code for the routines of types that do not fit into the engine's bank: assembled once for each such bank, with TYPE_BANK = 1
; and up. kinds.inc says which type lives where; objects.s puts the routines there.
;
; Each routine ends with a jump through the table `acts` to the next object's routine (NEXT_OBJECT), and that jump reads the table in the bank
; that it stands in. So every bank of code has the table, at the same address: a routine of the bank itself is entered straight, at no cost;
; one of another bank through a jml here, 4 cycles. What the walks need besides (the change of window, the end, an object that acts
; alone) lives in the engine's bank and is reached the same way.
.include "engine.inc"
.include "kinds.inc"
.import far_act_end : far, far_act_back : far
.segment .sprintf("ACTS%d", TYPE_BANK)
table:
	KIND_ENTRIES
.repeat 4, WIN
	.word .loword(.ident(.sprintf("to_window_%d_0", WIN))), .loword(.ident(.sprintf("to_window_%d_1", WIN)))
.endrepeat
	.word .loword(to_end)
	.word .loword(none_here_0), .loword(none_here_1)
	.word .loword(to_back)
.assert .loword(table) = .loword(acts), lderror, "the table of routines has to begin at the same place in every bank of code"

.segment .sprintf("TYPES%d", TYPE_BANK)
; A type without a routine, and an object that is gone: on to the next one
.repeat 2, H
.ident(.sprintf("none_here_%d", H)):
	ldx <r_go + H * RECORD_SIZE
	lda <r_page + H * RECORD_SIZE
	tcd
	jmp (.loword(acts),x)
.endrepeat
	KIND_WAYS
.repeat 4, WIN
.repeat 2, H
	.import .ident(.sprintf("far_window_%d_%d", WIN, H)) : far
.ident(.sprintf("to_window_%d_%d", WIN, H)):
	jml .ident(.sprintf("far_window_%d_%d", WIN, H))
.endrepeat
.endrepeat
to_end:	jml far_act_end
to_back: jml far_act_back

; The original's random numbers, for all routines of this bank (objects.s, RANDOM_HERE)
.include "random.inc"
	.export .ident(.sprintf("random_next_%d", TYPE_BANK)), .ident(.sprintf("random_between_%d", TYPE_BANK)), .ident(.sprintf("random_below_%d", TYPE_BANK))
.ident(.sprintf("random_next_%d", TYPE_BANK)):
	RANDOM_NEXT
.ident(.sprintf("random_between_%d", TYPE_BANK)):
	RANDOM_BETWEEN
.ident(.sprintf("random_below_%d", TYPE_BANK)):
	RANDOM_BELOW
