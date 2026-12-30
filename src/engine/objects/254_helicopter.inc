; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 254
; NAME helicopter
; BANK 5
; The helicopter of the endings (type 254; rooms 62, 70 and 78): it stands still. It brings its two blades (255), which turn from its state 20 on,
; and scripts let its passengers out: state 30 Momorin, 40 all three. They set its direction too: it looks to the right with the hatch open. The
; original's 0x457B00.
; States: 0 makes the blades, 1 stands, 20 lets the blades turn, 30 and 40 let passengers out; after each of these three it is 21.

	ROUTINE helicopter
	lda e_state
	beq @first
	cmp #20
	beq @starts
	cmp #30
	bne :+
	jmp @momorin
:	cmp #40
	bne :+
	jmp @all
:	NEXT_OBJECT
@starts:
	stz e_timer
@out:	lda #21
	sta e_state
	NEXT_OBJECT

@first:	inc e_state
	NEW_BESIDE POS($2400), -POS($7200)
	NEW_PLAIN
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_HELICOPTER_BLADE
	NEW_BESIDE -POS($4000), -POS($6800)
	stz new_dir			; DIR_RIGHT
	MAKE TYPE_HELICOPTER_BLADE
	NEXT_OBJECT

@momorin:
	NEW_BESIDE -POS($1600), -POS($1C00)
	NEW_PLAIN
	MAKE TYPE_MOMORIN
	jmp @out
; Momorin (223), Santa (40) and Chaco (93), beside each other
@all:	NEW_BESIDE -POS($1200), -POS($1C00)
	NEW_PLAIN
	MAKE TYPE_MOMORIN
	NEW_BESIDE -POS($2C00), -POS($1C00)
	MAKE TYPE_SANTA
	NEW_BESIDE -POS($4600), -POS($1C00)
	MAKE TYPE_CHACO
	jmp @out
