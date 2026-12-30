; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 320
; NAME curly_carried_shooting
; BANK 3
; Curly on Quote's back in the Sacred Grounds (type 320; rooms 80 to 82 and 84 to 88): she looks the other way and has her own gun (321). She follows a
; place beside him, half of the way in each step, and is drawn whole pixels beside his picture (HANGS_ON_QUOTE, BESIDE_QUOTE), or both would shake against
; each other. The original's 0x4670C0.
; Pictures: 0 looks ahead, 1 up, 2 down. States: 0 new, 1 she is there. o_3, o_4 = her goal beside him, across and down.
.include "shared_follow.inc"
OWN_FIELDS
OWN "carried_shown_x", 2		; BESIDE_QUOTE
OWN "carried_shown_y", 2
CARRIED_BESIDE	= POS($E00)
CARRIED_ABOVE	= POS($600)
CARRIED_UP	= POS($1400)		; he looks up, on the ground: so does she
CARRIED_DOWN	= POS($1000)		; ... in the air: she looks down
CARRIED_OVER	= POS($1000)		; he looks down in the air: she looks up
.if STEPS = 50
CARRIED_STEP	= POS($200)		; in the pictures of his with an odd number
.else
CARRIED_STEP	= 449			; it adds up to 2 pixels as in the original: $400 * (1 - (1/2) ^ (5/6))
.endif

; Her goal from his place (o_3, o_4), and her picture: A
.macro CARRIED_AT across, down, picture
	lda #.loword(across)
	sta o_3
	lda #.loword(down)
	sta o_4
	lda #picture
.endmacro

carried_looks:				; he looks up or, in the air, down
	lda p_up
	bne @up
	lda p_touch
	jmi carried_ahead
	CARRIED_AT 0, -CARRIED_OVER, 1
	jmp carried_goes
@up:	lda p_touch
	bpl @air
	CARRIED_AT 0, -CARRIED_UP, 1
	jmp carried_goes
@air:	CARRIED_AT 0, CARRIED_DOWN, 2
	jmp carried_goes
; State 0: she begins just where he is, and her gun is made
carried_begins:
	inc e_state
	lda p_x
	sta e_x
	lda p_x + 2
	sta e_x + 2
	lda p_y
	sta e_y
	lda p_y + 2
	sta e_y + 2
	HANGS_ON_QUOTE
	stz e_carried_shown_x
	stz e_carried_shown_y
	NEW_PLAIN			; it goes to her by itself
	stz new_x
	stz new_x + 2
	stz new_y
	stz new_y + 2
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_CURLYS_CARRIED_GUN
	jmp carried_on

; A script has put him elsewhere in the room: half of the way for any distance. from = his place, offset = o_3 or o_4, place = hers. Changes A, X,
; o_1, o_2
.macro CARRIED_FAR from, offset, place
	ldx #0
	lda offset
	bpl :+
	dex
:	clc
	adc from
	sta o_1
	txa
	adc from + 2
	sta o_2
	HALF_WAY_FAR place
.endmacro
carried_far_x:
	CARRIED_FAR p_x, o_3, e_x
	jmp carried_down
carried_far_y:
	CARRIED_FAR p_y, o_4, e_y
	jmp carried_there

	ROUTINE curly_carried_shooting
	lda e_state
	jeq carried_begins
carried_on:
	lda p_up
	ora p_down
	jne carried_looks
; She looks ahead: her goal is behind him, and a little higher
carried_ahead:
	lda p_dir
	lsr a
	bcs @left
	CARRIED_AT -CARRIED_BESIDE, -CARRIED_ABOVE, 0
	bra carried_goes
@left:	CARRIED_AT CARRIED_BESIDE, -CARRIED_ABOVE, 0
; A = her picture, o_3 and o_4 = her goal: half of the way there, first across
carried_goes:
	cmp e_frame
	beq :+
	sta e_frame
	PICTURE_CHANGED
:	lda p_dir			; 0 or 1
	eor #1
	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda p_x + 1			; less than 50 pixels away, as always? HALF_WAY reaches no further than 64
	sec
	sbc e_x + 1
	clc
	adc #100
	cmp #2 * 100
	jcs carried_far_x
	lda p_x
	clc
	adc o_3
	sec
	sbc e_x
	HALF_WAY e_x
; Now up or down
carried_down:
	lda p_y + 1
	sec
	sbc e_y + 1
	clc
	adc #100
	cmp #2 * 100
	jcs carried_far_y
	lda p_y
	clc
	adc o_4
	sec
	sbc e_y
	HALF_WAY e_y
; Where the drawing shows her; and in each step in which his picture has an odd number she goes up by CARRIED_STEP
carried_there:
	BESIDE_QUOTE e_x, p_x, e_hung_x, e_carried_shown_x
	BESIDE_QUOTE e_y, p_y, e_hung_y, e_carried_shown_y
	lda p_frame
	lsr a
	bcc @holds
	lda e_y				; this stays in her place, so it adds up
	sbc #CARRIED_STEP		; C = 1
	sta e_y
	bcs @holds
	dec e_y + 2
@holds:	NEXT_OBJECT
