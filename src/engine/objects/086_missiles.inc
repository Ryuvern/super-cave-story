; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 86
; NAME missiles
; BANK 1
; SPRITES 96 98 65
; Missiles to pick up (type 86). The original's 0x438590. All that they do is in shared_pickup.inc, which also explains the three numbers.
OWN_FIELDS
OWN "pickup_seen", 2
.include "shared_pickup.inc"
	ROUTINE missiles
	PICKUP 3, 98, 65
