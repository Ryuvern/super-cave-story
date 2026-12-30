; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 161
; NAME pooh_bubble
; BANK 3
; BETWEEN x=bubble_rest_x y=bubble_rest_y
; SHARED bubble_x 4
; SHARED bubble_y 4
; Bubble of Black Pooh (type 161): it flies to and fro around the place that he (160, 162) gives all of them, and glitters now and then.
; The first hit makes a harmless ring of it. Up to sixty of them fly at once, so everything here is written out. The original's 0x447CB0.
; bubble_x, bubble_y = that place. Pictures: 1 as usual, 0 it glitters, 2 the ring.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "bubble_rest_x", 2
OWN "bubble_rest_y", 2
BUBBLE_PULL	= POS($40)
BUBBLE_FASTEST	= POS($11FD)
BUBBLE_LIFE	= 100		; it begins with more
BUBBLE_CHANCE	= 11		; it glitters when random(0, 10) is 2

; BUBBLE_GLITTERS: draws random(0, 10) of the original. The generator's step stands written out, and there is a question in place of the division:
; the rest of n / 11 is 2 when n - 2 is a multiple of 11, and then (n - 2) * (1 / 11 modulo 65536) is not above 65535 / 11.
; Out:     carry set when it is 2.
; Changes: A, X, Y, t_1.
; Cost:    121 cycles, counted; random_below alone takes 144.
.macro BUBBLE_GLITTERS
	lda #$43FD			; seed = seed * 214013 + 2531011, as in random.s
	sta FACTOR_1
	lda seed
	sta FACTOR_2
	asl a
	sta t_1
	lda seed + 2
	adc #0
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc t_1
	clc
	adc seed
	sta seed + 2
	sty seed
	and #$7FFF
	dec a
	dec a
	sta FACTOR_1
	lda #$8BA3			; 1 / 11 modulo 65536
	sta FACTOR_2
	lda #65535 / BUBBLE_CHANCE
	cmp PRODUCT
.endmacro

	ROUTINE pooh_bubble
	BETWEEN_BEGINS e_bubble_rest_x, e_bubble_rest_y
	SWING e_x, e_xspeed, bubble_x, BUBBLE_PULL, BUBBLE_FASTEST
	SWING e_y, e_yspeed, bubble_y, BUBBLE_PULL, BUBBLE_FASTEST
	lda e_frame
	beq @to_first
	dec a
	bne @end			; a ring stays one
	lda e_hp
	cmp #BUBBLE_LIFE
	bcc @to_bursts
	BUBBLE_GLITTERS
	bcc @end
	stz e_frame
	PICTURE_CHANGED
@end:	jmp @finish
@to_first:
	jmp @first
@to_bursts:
	jmp @bursts
@first:	HOLD HOLD_ACROSS | HOLD_DOWN	; its first step, or it glittered in the last one
	lda e_hp
	cmp #BUBBLE_LIFE
	bcc @bursts
	BUBBLE_GLITTERS
	bcs @ends_2
	inc e_frame
	PICTURE_CHANGED
@ends_2:
	jmp @finish
@bursts:
	BITS_OFF BIT_SHOOTABLE | BIT_STOPS_SHOTS
	stz e_damage
	lda #2
	sta e_frame
	PICTURE_CHANGED
	jmp @end
@finish:	BETWEEN_ENDS e_bubble_rest_x, e_bubble_rest_y
