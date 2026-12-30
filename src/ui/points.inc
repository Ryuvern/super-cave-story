; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The unpacker of the credits' big pictures, points.s: what credits.s shares with it. credits_gen.inc comes first.
STAGE_WALLS	= $800			; what the empty stage 0 has of WALL_MAP and of NEAR_MAP: 25 by 20 bytes, and some more
PICTURE_CELLS	= WALL_MAP + STAGE_WALLS ; the picture that is ready, or that is being unpacked: its cells ...
PICTURE_MAP	= PICTURE_CELLS + PICTURE_CELLS_MOST * 32	; ... and its map, the columns 1 to 19 one after the other
PICTURE_STEPS	= 4			; places of a picture that slides in
.global points_again, points_ask		; points.s
.global points_due : far, points_number : far, points_ready : far
.global credits_list : far			; credits.s
