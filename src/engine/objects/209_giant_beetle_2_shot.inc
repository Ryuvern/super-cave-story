; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 209
; NAME giant_beetle_2_shot
; BANK 1
; SPRITES 496
; The shot of the second giant beetle (208), which NXEngine does not have: four pictures of three steps, 300 steps at most. The original's 0x450280.
; What it does is in shared_plain_shot.inc.
.include "shared_plain_shot.inc"
	ROUTINE giant_beetle_2_shot
	PLAIN_SHOT 2, 4, 300
