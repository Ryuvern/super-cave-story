; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 15
; NAME chest_closed
; BANK 0
; Chest, closed (type 15): it glints now and then, by chance (1 in 31 steps), three pictures, two steps each. As a gift (direction right) it jumps out
; of smoke. The original's 0x429BF0. Its script gives what is in it and makes an open one (21) of it.
; State 1 = it waits for its glint, 2 = the glint. e_animtimer = steps of this picture.
.include "shared_gift.inc"
.include "shared_chance.inc"
CHEST_FALL	= ACCEL($40)
CHEST_FASTEST	= SPEED($5FF)
CHEST_GLINT	= TIME(2)

	ROUTINE chest_closed
	lda e_state
	dec a
	bne @not_waiting
@open:	lda e_frame
	bne @no_glint
@chance:
	unless_tick @falls
	RANDOM_IS 31, 0, @glints
@falls:	IF_RESTS @moves			; it stands: all the time
	NEXT_OBJECT
@moves:	jmp @falling
@not_waiting:
	jmp @other
@glints:
	lda #2
	sta e_state
	bra @falls
@no_glint:
	stz e_frame
	PICTURE_CHANGED
	bra @chance

@first:	jmp @begins
@other:	bmi @first
	dec a
	bne @falls			; no state of its own
	unless_tick @falls
	lda e_animtimer
	inc a
	cmp #CHEST_GLINT
	bcs @next
	sta e_animtimer
	bra @falls
@next:	stz e_animtimer
	PICTURE_CHANGED
	lda e_frame
	inc a
	cmp #3
	bcs @last
	sta e_frame
	bra @falls
@last:	stz e_frame
	lda #1
	sta e_state
	bra @falls
@falling:
	GIFT_FALLS CHEST_FALL, CHEST_FASTEST

; Its first step. As a gift it goes up out of four clouds; on the map (direction left) it only stands there
@begins:
	inc e_state
	BITS_ON BIT_TALK_EVENT
	lda e_dir
	bne @wait
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	NEW_HERE
	ldy #12
	ldx #4
	tya
	jsr smoke_thrown
@wait:	jmp @open
