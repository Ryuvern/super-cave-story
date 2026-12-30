; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What a new object of each type starts with: records ready to copy, made by make_kinds.py. The fields: record.inc.
.include "engine.inc"
.segment "KINDS"		; at the start of a bank
kind_data:
	.incbin "kinds.bin"
whole_steps:			; 1 for each type whose speeds are the original's own, not 5/6 of them (after.s, solid)
	.incbin "whole_steps.bin"
