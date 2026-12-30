; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 14
; NAME santas_key
; BANK 1
; Santa's key (type 14): it lies on the floor of Grasstown and glints, three pictures, two steps each.
; As a gift (direction right) it jumps out of smoke.
; The original's 0x429A30. States: 0 new, 1 it is there. What happens when Quote takes it is its script's.
; e_animtimer = steps of this picture.
.include "shared_gift.inc"
KEY_FALL	= ACCEL($40)
KEY_FASTEST	= SPEED($5FF)
KEY_GLINT	= TIME(2)

	ROUTINE santas_key
	lda e_state
	beq @first
@glints:
	unless_tick @falls
	lda e_animtimer
	inc a
	cmp #KEY_GLINT
	bcs @next
	sta e_animtimer
@falls:	IF_RESTS @moves			; it lies: all the time
	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	bra @falls
@first:	jmp @begins
@moves:	GIFT_FALLS KEY_FALL, KEY_FASTEST

; Its first step. As a gift it goes up out of four clouds; on the map (direction left) it only lies there
@begins:
	inc e_state
	lda e_dir
	bne @back
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	NEW_HERE
	ldy #12
	ldx #4
	tya
	jsr smoke_thrown
@back:	jmp @glints
