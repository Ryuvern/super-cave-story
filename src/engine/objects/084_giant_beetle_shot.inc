; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 84
; NAME giant_beetle_shot
; BANK 1
; The shot of the giant beetle (58) (type 84): four pictures of three steps, 300 steps at most. The original's 0x438250.
.include "shared_plain_shot.inc"
	ROUTINE giant_beetle_shot
	PLAIN_SHOT 2, 4, 300
