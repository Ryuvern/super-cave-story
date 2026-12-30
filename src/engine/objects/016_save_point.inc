; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 16
; NAME save_point
; BANK 0
; Save point (type 16): a turning disk, eight pictures, three steps each.
; As a gift (direction right) it jumps out of smoke and serves from the floor on.
; The original's 0x429E00. States: 0 new, 1 it is there. BIT_TALK_EVENT = Quote can use it.
; e_animtimer = steps of this picture.
.include "shared_gift.inc"
SAVE_FALL	= ACCEL($40)
SAVE_FASTEST	= SPEED($5FF)
SAVE_TURNS	= TIME(3)

	ROUTINE save_point
	lda e_state
	beq @first
@turns:	unless_tick @falls
	lda e_animtimer
	inc a
	cmp #SAVE_TURNS
	bcs @next
	sta e_animtimer
@falls:	IF_RESTS @moves			; it stands: all the time
	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #7
	sta e_frame
	PICTURE_IS_A
	bra @falls
@first:	jmp @begins
@moves:	bit e_touch			; before it rests it comes here at least once
	bpl @fall
	lda e_state
	dec a
	bne @fall			; no state of its own
	lda #BIT_TALK_EVENT
	tsb e_bits
@fall:	GIFT_FALLS SAVE_FALL, SAVE_FASTEST

; Its first step. As a gift it goes up out of four clouds and cannot be used before it has landed
@begins:
	inc e_state
	BITS_ON BIT_TALK_EVENT
	lda e_dir
	bne @back
	BITS_OFF BIT_TALK_EVENT
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	NEW_HERE
	ldy #12
	ldx #4
	tya
	jsr smoke_thrown
@back:	jmp @turns
