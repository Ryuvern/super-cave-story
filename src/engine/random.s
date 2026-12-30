; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The original's random generator (the C library's), its sine, and events.
; For all routines here: SA-1, A and X 16 bits, any D, DB = 0. What a routine changes besides A and the flags stands at its head.
.include "engine.inc"
.segment "ENGINE"

.include "random.inc"

; The three ways to a random number. Each draws one number from the generator, as the original does at the same place, so the order of the calls
; counts. random_next: A = the generator's next 15 bits. Changes X, Y, t_1
random_next:
	RANDOM_NEXT
; random_between: A = random(X, Y) of the original, both ends included. Changes X, Y, t_1, t_2, t_3
random_between:
	RANDOM_BETWEEN
; The same from another bank
frandom_between:
	jsr random_between
	rtl

; random_below: A = random(0, A - 1), A from 1 to 32767. Changes X, Y, t_1, t_3
random_below:
	RANDOM_BELOW

; sine_times, cosine_times: A = w_1 * sine of the angle A (256 = once around) / 512, rounded towards 0, as the original's with its table
; of 512 * sine. w_1 is not negative. Keeps Y. Changes X.
cosine_times:
	clc
	adc #64
sine_times:
	and #$00FF
	asl a
	tax
	lda w_1
	sta FACTOR_1
	lda f:sine,x
	bmi @below
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1			; / 256
	lsr a
	rts
@below:
	eor #$FFFF
	inc a
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	lsr a
	eor #$FFFF
	inc a
	rts

; event_new: A = kind, Y = number. Returns X = its place, with kind and number written, C = 0. C = 1: no room, nothing was written.
; The caller writes the rest to f:EVENTS + 4,x and so on (engine.inc has the fields). What an event says is done by others behind the step. Keeps Y.
event_new:
	ldx event_end
	cpx #EVENT_SPACE - EVENT_KEPT
	bcs @none
	sta f:EVENTS,x
	tya
	sta f:EVENTS + 2,x
	txa
	adc #EVENT_SIZE
	sta event_end
	clc
@none:
	rts

; sound_new: an event for sound A, the original's number. Without room for it the sound is left out (C = 1). Changes A, X, Y.
sound_new:
	tay
	lda #EVENT_SOUND
	jmp event_new

.segment "ENGINE_DATA"
.if STEPS <> 50
; What part of the last step is still to come after a frame with so many frames that count before the next one that does not (steps_left): half of
; 65,536 * k/6, for twice a speed (objects/shared_between.inc)
between_parts:
	.word 27307, 21845, 16384, 10923, 5461
	.word 1				; steps_left = 5: the frame without a step, which counts only behind a door (scripts_step). Not 0: SHOWN_WAY takes a way to the left or up for less than 0
.endif
sine:	.incbin "sine.bin"
