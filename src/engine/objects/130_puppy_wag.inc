; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 130
; NAME puppy_wag
; BANK 3
; Puppy (type 130): it looks at Quote and wags its tail when he is near. The original's 0x441000. Where: Jenka's House, the Small Room, and a scene
; of the ending; scripts make it in the Sand Zone, too.
; States: 0 new, 1 stands, 2 eyes shut. e_timer = steps with its eyes shut, e_animtimer = of this picture.
; wag_frame = the original's picture: 0 stands, 1 eyes shut, 2 and 3 wags. 0 and 2 look the same, but another one follows each. e_frame = the
; sprite's picture for it: 0, 2, 0, 1.
.include "shared_people.inc"		; CHANCE, FALLS_ON
OWN_FIELDS
OWN "wag_frame", 2
WAG_FALL	= ACCEL($40)
WAG_FASTEST	= SPEED($5FF)
WAG_SEES	= POS($C000)
WAG_NEAR	= POS($8000)
WAG_ABOVE	= POS($4000)			; so far above it he may be, and so far below
WAG_BELOW	= POS($2000)
WAG_BLINKS	= TIME(8)
WAG_PICTURE	= TIME(3)

	ROUTINE puppy_wag
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	unless_tick @looks
	CHANCE 120, 10, @to_blink
@looks:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, WAG_BELOW, WAG_ABOVE, @falls
	lda e_x + 1
	sec
	sbc p_x + 1
	sta w_1
	WITHIN_2 e_x, p_x, WAG_SEES, WAG_SEES, @falls
	jmp @sees
@falls:	IF_RESTS @to_fall
	NEXT_OBJECT
@to_fall:
	jmp @fall
@to_blink:
	jmp @blinks
@other:	bpl @shut
	lda #1
	sta e_state
	stz e_wag_frame
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	BITS_ON BIT_TALK_EVENT
	jmp @stands
@shut:	unless_tick @falls		; eyes shut
	lda e_timer
	inc a
	sta e_timer
	cmp #WAG_BLINKS + 1
	bcc @falls
	lda #1
	sta e_state
	stz e_wag_frame
	stz e_frame
	PICTURE_CHANGED
	bra @falls
@blinks:
	stz e_timer
	lda #1
	sta e_wag_frame
	inc a
	sta e_state
	sta e_frame			; the sprite's picture 2
	PICTURE_CHANGED
	jmp @looks

@sees:	lda w_1				; it looks at him, and he may be near enough
	beq @close
	bmi @right
@left:	ldx e_dir
	cpx #DIR_LEFT
	beq :+
	ldx #DIR_LEFT
	stx e_dir
	PICTURE_CHANGED
:	cmp #WAG_NEAR / 256
	bcc @wags
	bne @far
	sep #$20			; the same half pixel
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @far
@wags:	unless_tick @far
	lda e_animtimer
	inc a
	cmp #WAG_PICTURE + 1
	bcs @next
	sta e_animtimer
@far:	jmp @falls
@next:	stz e_animtimer
	lda e_wag_frame
	inc a
	cmp #4
	bcc :+
	lda #2
:	sta e_wag_frame
	lsr a				; 1 -> 2, 3 -> 1, 2 -> 0
	bcc @even
	eor #$FFFF
	adc #3 - 1
	bra @shown
@even:	lda #0
@shown:	sta e_frame
	PICTURE_CHANGED
	jmp @falls
@close:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	lda #0				; keeps C
	bcc @left
@right:	ldx e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	cmp #.loword(-(WAG_NEAR / 256))
	beq :+
	bcs @wags
	cmp #0
	beq @wags
	jmp @falls
:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @wags
	jmp @falls
@fall:	FALLS_ON WAG_FALL, WAG_FASTEST
