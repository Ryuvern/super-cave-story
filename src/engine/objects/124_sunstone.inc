; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 124
; NAME sunstone
; BANK 3
; Sun stone (type 124): a big stone that shuts a way. A script (state 10) lets it move through walls, the way it looks, until the script stops it.
; The original's 0x43FEF0. Where: the Sand Zone, two of them.
; States: 0 new, 1 lies still, 10 begins to move, 11 moves. e_timer = steps of the way.
STONE_MOVES	= SPEED($80)
STONE_SOUND	= TIME(8)			; every eighth step
STONE_QUAKE	= TIME(20)

	ROUTINE sunstone
	lda e_state
	dec a
	bne @other
@stays:	lda e_bits
	and #BIT_NO_WALLS
	ora e_frame
	bne @stops
	NEXT_OBJECT
@stops:	BITS_OFF BIT_NO_WALLS
	stz e_frame
	PICTURE_CHANGED
	HOLD 0
	NEXT_OBJECT
; Here A = the state less 1
@other:	bpl @moves
	lda e_x				; the map holds it 8 pixels too high and too far left
	clc
	adc #POS($1000)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #POS($1000)
	sta e_y
	bcc :+
	inc e_y + 2
:	inc e_state
	bra @stays

@moves:	cmp #11 - 1
	beq @on
	cmp #10 - 1
	beq @begins
	NEXT_OBJECT
@begins:
	inc e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	BITS_ON BIT_NO_WALLS
	lda e_dir			; held only the way it moves: the room quakes, and the other way it has to keep still against the walls
	lsr a
	bne :+
	HOLD HOLD_ACROSS
	bra @on
:	HOLD HOLD_DOWN
@on:	lda e_dir
	lsr a
	bne @down			; DIR_DOWN 3 and DIR_UP 2 end here
	bcs @left
	lda #STONE_MOVES
	bra @across
@left:	lda #.loword(-STONE_MOVES)
@across:
	MOVE_BY_A e_x
	bra @shakes
@down:	lda #STONE_MOVES
	bcs :+
	lda #.loword(-STONE_MOVES)
:	ldx e_dir
	cpx #DIR_DOWN + 1
	bcs @shakes			; no direction at all
	MOVE_BY_A e_y
@shakes:
	unless_tick @none
	inc e_timer
	lda e_timer
	and #STONE_SOUND - 1
	bne :+
	SOUND SOUND_QUAKE
:	QUAKE STONE_QUAKE
@none:	NEXT_OBJECT
