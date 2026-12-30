; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Where the weapons keep for each column and each row of 32 pixels, modulo 512, which shots are near: a bit for each of the first 16 (shot.inc)
FAR_MARKS_X	= $41F500
FAR_MARKS_Y	= $41F508
; ... and where they count how many shots of each weapon live, a word each: the wild Toroko (140) asks for the fireballs' (weapon 3 of the original)
FAR_SHOTS_OF	= $41F454
; ... at 60 steps: the clocks of the shots, what a new one gets, whose places are free a frame later, and whether a gun may fire in advance (shots.s,
; fire.s)
FAR_SHOTS_STILL	= $41F452
CLOCKS_FIRST	= $0100			; a clock is one of six bits, from here ...
CLOCKS_END	= $4000			; ... to the one before this
FAR_SHOTS_BORN	= $41F4D0
FAR_HELD_WEAPON	= $41F4D4
FAR_HELD_MORE	= $41F4D6
FAR_GUN_WARY	= $41F4DC
MARK_CELLS	= $03C0			; a place from its second byte on, AND this: from the first column or row
; The shots themselves, for who has to count those of one type (Curly's gun, 321): the record before the first one, and where a record has the address
; of the next one (in the window: its lower 13 bits count) and its type
FAR_SHOT_HEAD	= $41F400
SHOT_HAS_NEXT	= 6
SHOT_HAS_TYPE	= 8
