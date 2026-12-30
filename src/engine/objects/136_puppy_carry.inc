; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 136
; NAME puppy_carry
; BANK 3
; REST off
; Puppy that Quote carries (type 136): it lies on his back and blinks now and then. The original's 0x442340. Where: in all rooms of the Sand Zone
; between which he may carry one.
; States: 0 new, 1 eyes open, 2 shut. e_timer = steps with its eyes shut.
; In the pictures of his with an odd number (a foot in front, in the air ...) it lies one pixel higher. The original takes its picture from one row
; further down for that and leaves the place alone; here the place is a pixel higher, and nobody else reads it.
.include "shared_people.inc"		; CHANCE
.include "shared_follow.inc"
OWN_FIELDS
CARRIED_BLINKS	= TIME(8)
CARRIED_BESIDE	= POS($800)
CARRIED_ABOVE	= POS($1400)
CARRIED_STEP	= POS($200)
.ifndef p_frame
	.global p_frame			; the picture he shows: src/player
.endif

	ROUTINE puppy_carry
	unless_tick @moves
	lda e_state
	dec a
	beq @open
	jmp @other
@open:	CHANCE 120, 10, @to_blink
; Every step: its place on his back, and which way he looks
@moves:	lda p_y
	sta e_hung_y
	lda p_frame
	lsr a
	lda #.loword(-CARRIED_ABOVE)
	bcc :+
	lda #.loword(-CARRIED_ABOVE - CARRIED_STEP)
	clc
:	adc p_y
	sta e_y
	lda p_y + 2
	adc #$FFFF
	sta e_y + 2
	lda p_dir
	cmp #DIR_LEFT
	beq @left
	lda e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	lda p_x
	sta e_hung_x
	sec
	sbc #CARRIED_BESIDE
	sta e_x
	lda p_x + 2
	sbc #0
	sta e_x + 2
	NEXT_OBJECT
@to_blink:
	jmp @blinks
@left:	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda p_x
	sta e_hung_x
	clc
	adc #CARRIED_BESIDE
	sta e_x
	lda p_x + 2
	adc #0
	sta e_x + 2
	NEXT_OBJECT

@blinks:
	stz e_timer
	lda #2
	sta e_state
	sta e_frame			; the sprite's picture 2
	PICTURE_CHANGED
	jmp @moves
@other:	bpl @shut
	lda #BIT_TALK_EVENT
	trb e_bits
	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	HANGS_ON_QUOTE
	jmp @open
@shut:	lda e_timer
	inc a
	sta e_timer
	cmp #CARRIED_BLINKS + 1
	bcs :+
	jmp @moves
:	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @moves
