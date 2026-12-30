; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the fuzz's core (187) and the five small ones (188) share. Both keep their place on the circle in fuzz_angle, the first of their own bytes.
; 256 = once around, in the lower byte; at 60 steps the upper byte has the thirds, because the core turns by 3 1/3 in a frame.
.ifndef FUZZ_CORE
FUZZ_CORE	= 187
FUZZ_PICTURE	= TIME(3)
.endif
