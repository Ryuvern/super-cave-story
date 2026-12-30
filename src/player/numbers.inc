; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; His numbers. The original's are written in the macros below and converted for the steps of this build. At 50 steps every number is exactly the
; original's.
.ifndef NUMBERS_INC
NUMBERS_INC = 1

; Speeds 1/8192 pixel for each step, 16 times finer than the original's 1/512
FINE		= 16

; S_5FF is the speed $5FF of the original, in 1/512 pixel for each of its steps; G_50 is $50 more speed for each step; U_200 a speed as the
; engine has it; T_50 is 50 of its steps. (No functions like S($5FF): .define takes the rest of the line for its parameter.)
.macro ORIGINAL_SPEED name, number
	.if STEPS = 50
	name = (number) * FINE
	.else
	name = ((number) * FINE * 5 + 3) / 6
	.endif
.endmacro
.macro ORIGINAL_GAIN name, number
	.if STEPS = 50
	name = (number) * FINE
	.else
	name = ((number) * FINE * 25 + 18) / 36
	.endif
.endmacro
	ORIGINAL_SPEED S_33, $33
	ORIGINAL_SPEED S_19, $19
	ORIGINAL_SPEED S_100, $100
	ORIGINAL_SPEED S_180, $180
	ORIGINAL_SPEED S_200, $200
	ORIGINAL_SPEED S_280, $280
	ORIGINAL_SPEED S_2FF, $2FF
	ORIGINAL_SPEED S_30C, $30C
	ORIGINAL_SPEED S_400, $400
	ORIGINAL_SPEED S_500, $500
	ORIGINAL_SPEED S_5FF, $5FF
	ORIGINAL_GAIN G_10, $10
	ORIGINAL_GAIN G_20, $20
	ORIGINAL_GAIN G_28, $28
	ORIGINAL_GAIN G_40, $40
	ORIGINAL_GAIN G_50, $50
	ORIGINAL_GAIN G_55, $55
	ORIGINAL_GAIN G_80, $80
	ORIGINAL_GAIN G_100, $100
T_5		= 5 * STEPS / 50
T_50		= 50 * STEPS / 50
T_60		= 60 * STEPS / 50
T_128		= 128 * STEPS / 50
T_1000		= 1000 * STEPS / 50

; WALK: so much more speed in each step with an arrow held on the ground. Above WALK_LIMIT, in the air WALK_LIMIT_AIR, the arrow gives no more.
; SLOWS: what the ground takes in each step. _WET: the same in water
.if STEPS = 50
MIDSTEP		= 0
WALK		= 85 * FINE
WALK_LIMIT	= 812 * FINE
WALK_LIMIT_AIR	= 812 * FINE
SLOWS		= 51 * FINE
WALK_WET	= 42 * FINE
WALK_LIMIT_WET	= 406 * FINE
WALK_LIMIT_AIR_WET = 406 * FINE
SLOWS_WET	= 25 * FINE
G_88		= $88 * FINE
LOOK_STEP	= 256			; 1/256 pixel
SLOT_SHARE	= 0
CAMERA_AFTER	= 0			; the camera follows the place that he had before his movement, as in the original
.elseif STEPS = 60
MIDSTEP		= 6554			; a tenth of a step's change of speed is added to its way
; The original's walking speed goes round in a circle of five numbers. Converted and rounded the circle would not close
WALK		= 950
WALK_LIMIT	= 674 * FINE + 1
WALK_LIMIT_AIR	= 676 * FINE
SLOWS		= 570
WALK_WET	= 467
WALK_LIMIT_WET	= 337 * FINE + 6
WALK_LIMIT_AIR_WET = 338 * FINE
SLOWS_WET	= 278
G_88		= WALK + SLOWS		; 1,511, but then who walks against a current would get slower: in the original the three cancel out
LOOK_STEP	= 213
SLOT_SHARE	= 26			; of 64: the far edge of an opening one tile high (walls.s)
CAMERA_AFTER	= 1			; ... after it
.else
.error "STEPS: 50 or 60"
.endif

LOOK_LIMIT	= 64 * 256
STANDSTILL	= S_33			; at this speed or less he does not move sideways
STANDSTILL_WET	= S_19

; From a speed here to UNIT parts of a pixel: / 16 or / 8. The same through the multiplier, the rest in the lower word
TO_UNIT		= 13 - UNIT_SHIFT
SPREAD		= 1 << (16 - TO_UNIT)

U_80		= S_100 >> (TO_UNIT + 1)
U_180		= S_180 >> TO_UNIT
U_200		= S_200 >> TO_UNIT
U_300		= 3 * (S_100 >> TO_UNIT)
U_400		= S_400 >> TO_UNIT

; A = A / 2 ^ n, signed, rounded down. 5 + 2 n cycles + 3
.macro ASR count
	.repeat count
	lsr a
	.endrepeat
	eor #$8000 >> (count)
	sec
	sbc #$8000 >> (count)
.endmacro
.endif
