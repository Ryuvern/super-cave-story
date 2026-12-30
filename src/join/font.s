; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The letters for the platform's test of the memory at power-on and its numbers on the screen, until the interface brings its own.
.export font_chr
.segment "GAMEDATA"		; (bank $01: it goes to video memory by DMA)
font_chr:	.incbin "font.chr"
