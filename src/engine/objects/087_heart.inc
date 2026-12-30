; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 87
; NAME heart
; BANK 1
; SPRITES 95 97 65
; A heart, life to pick up (type 87). The original's 0x438850. All that it does is in shared_pickup.inc, which also explains the three numbers.
OWN_FIELDS
OWN "pickup_seen", 2
.include "shared_pickup.inc"
	ROUTINE heart
	PICKUP 6, 97, 65
