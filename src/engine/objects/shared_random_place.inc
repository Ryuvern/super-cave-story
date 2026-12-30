; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; RANDOM_PLACE: a random place of who teleports (247, 263): own (4 bytes) = random(from, to) * a tile, both ends included. Changes A, X, Y, t_1,
; t_2, t_3
.if .not .definedmacro(RANDOM_PLACE)
.macro RANDOM_PLACE own, from, to
	ldx #from
	ldy #to
	jsr random_between
	tax
	lsr a
	lsr a
	lsr a
	sta own + 2
	txa
	and #7
	xba
	.repeat 5
	asl a
	.endrepeat
	sta own
.endmacro
.endif
