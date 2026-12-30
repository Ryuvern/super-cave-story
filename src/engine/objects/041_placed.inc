; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 41 43 91 100 193 194 222 229 230 234 360
; NAME placed
; BANK 0
; Still pictures that move themselves to their place in their first step: broken door (41), chalkboard (43), cage (91), grate (100), broken
; motorbike (193), what is left of the blue robot (194), jail grating (222), the red flowers' sprouts (229), blooming (230) and picked (234),
; the last line of the credits (360). In their order the original's 0x42DE00, 0x42E9F0, 0x439B50, 0x43B350, 0x44DE20, 0x44DEA0, 0x452470, 0x4530D0,
; 0x453190, 0x453E60 and 0x46EA90. States: 0 new, 1 at its place.

	ROUTINE placed
	lda e_state
	beq @first
	NEXT_OBJECT

; Its line in the table says how far it has to go. Each type of TYPES above needs one: the search ends nowhere else
@first:	inc e_state
	lda e_type
	ldx #.loword(-6)
@look:	inx
	inx
	inx
	inx
	inx
	inx
	cmp f:@table,x
	bne @look
	lda f:@table + 2,x		; the upper words are 0 or, for a number below 0, $FFFF
	clc
	adc e_x
	sta e_x
	bcc :+
	inc e_x + 2
:	lda f:@table + 2,x
	bpl :+
	dec e_x + 2
:	lda f:@table + 4,x
	clc
	adc e_y
	sta e_y
	bcc :+
	inc e_y + 2
:	lda f:@table + 4,x
	bpl :+
	dec e_y + 2
:	NEXT_OBJECT
@table:	; type, to the right, down
	.word 41, 0, .loword(-POS($2000))
	.word 43, 0, .loword(-POS($2000))
	.word 91, 0, POS($2000)
	.word 100, 0, POS($2000)
	.word 193, POS($3000), 0
	.word 194, 0, POS($800)
	.word 222, 0, .loword(-POS($1000))
	.word 229, 0, .loword(-POS($2000))
	.word 230, .loword(-POS($2000)), .loword(-POS($2000))
	.word 234, 0, POS($2000)
	.word 360, .loword(-POS($1000)), .loword(-POS($1000))
