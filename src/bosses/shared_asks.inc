; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for the bosses' routines that ask other parts of the game and count: quakes, sounds that stop, the star, random speeds,
; "is it a multiple of n". Every boss but the Heavy Press uses them, some through shared_words.inc. D = PARTS as in a boss's routine, and it is so
; again behind each. They change A, X, Y.
.ifndef BOSS_ASKS_INC
BOSS_ASKS_INC = 1
.global camera_quake, fsound_stop, star_start, star_gone, star_x, star_y
.global cam_x, cam_y

; A far routine of another part of the game that takes no number: D = $3000 for it
.macro BOSS_FAR routine
	pea PARTS
	lda #$3000
	tcd
	jsl routine
	pld
.endmacro
; The room shakes weakly for so many steps (0x40F310)
.macro BOSS_QUAKE count
	pea PARTS
	lda #$3000
	tcd
	lda #count
	jsl camera_quake
	pld
.endmacro
; This sound goes on no longer
.macro BOSS_SOUND_STOPS number
	pea PARTS
	lda #$3000
	tcd
	lda #number
	jsl fsound_stop
	pld
.endmacro
.macro BOSS_SOUND number
	lda #number
	jsr sound_new
.endmacro

; The white star of a beaten boss (the original's flash 1) at the middle of part 0
.macro BOSS_STAR
	lda e_x + 1			; / 256
	lsr a
	sta star_x
	lda e_y + 1
	lsr a
	sta star_y
	BOSS_FAR star_start
.endmacro
; 51 steps later, in the step that takes the boss away. The original's star is white all over the screen then; with soft flashes there is no star
.macro BOSS_GONE
	BOSS_FAR star_gone
.endmacro

; A = a speed of the original's, -$1FFF to $1FFF: the same for this build, 5/6 of it at 60 steps. Changes A only
.macro BOSS_SPEED_IS_A
	.if STEPS <> 50
	asl a
	sta FACTOR_1
	lda #27307			; 5/6 * 32768
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	adc #0
	.endif
.endmacro

; Goes on when A, 0 to 32767, is a multiple of 3, 5 or 9, else to `no`, a short branch: multiplied with 1 / number modulo 65536 only multiples
; stay small. 25 cycles. Changes A
.macro IS_MULTIPLE number, no
	.assert (number) = 3 .or (number) = 5 .or (number) = 9, error, "IS_MULTIPLE: 3, 5 or 9"
	sta FACTOR_1
	.if (number) = 3
	lda #$AAAB
	.elseif (number) = 5
	lda #$CCCD
	.else
	lda #$8E39
	.endif
	sta FACTOR_2
	nop
	lda #32767 / (number)
	cmp PRODUCT
	bcc no
.endmacro
.endif
