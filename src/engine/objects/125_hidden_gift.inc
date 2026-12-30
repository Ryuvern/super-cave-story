; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 125
; NAME hidden_gift
; BANK 1
; SPRITES 0
; A hidden gift (type 125): nothing to see until it is shot; then it is a heart (direction left) or a missile. They stay until somebody takes them
; (direction right). The original's 0x4400D0. Where: most of them in the Waterway; the Egg Corridor and an egg's room, the Sand Zone, both rooms of
; Cthulhu.
GIFT_LIFE	= 990			; of 1,000

	ROUTINE hidden_gift
	lda e_hp
	cmp #GIFT_LIFE
	bmi @opens
	NEXT_OBJECT
@opens:	NEW_HERE
	ldx #8
	txa
	CALL_NEAR smoke_right
	SOUND SOUND_SMALL_CRASH
	NEW_HERE
	NEW_PLAIN
	stz new_dir			; right
	lda e_dir
	cmp #DIR_LEFT
	beq @heart
	MAKE TYPE_MISSILE, 0		; the first free place of all, as in the original
	bra @gone
@heart:	MAKE TYPE_HEART, 0
@gone:	OBJECT_ENDS
