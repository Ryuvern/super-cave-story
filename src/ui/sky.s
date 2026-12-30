; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What stands behind the title and behind the screens that it opens: the moonlit sky with moving clouds, or the original's flat grey. The setting
; set_title_plain chooses; a change shows at once, because the sky's tiles lie in video memory either way.
;
; The sky is stage 53's: its pictures, moon, shades and light come from the colour effects, the way of its clouds from the
; backgrounds. On the grey nothing of either runs, so Glow and Shaded Skies cannot reach it.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.include "colour.inc"
.include "backgrounds.inc"
.include "sky_gen.inc"
.import jobs_53 : abs			; the backgrounds' data
.export sky_close, sky_load, sky_frame, sky_shown, sky_due, sky_wait

SKY_STAGE	= 53			; the coast at night: the only sky with a moon and no fog
SKY_LEFT	= 56			; first column of the still part, so that the moon stands to the right of the name

.segment "BWREST1" : far
sky_wait:	.res 2			; dark frames until the sky's tiles are sent; 0 = they are there
sky_shown:	.res 2			; SKY_...
sky_due:	.res 2			; not 0: the title's own colours have to be sent, too
sky_star:	.res 2			; not 0: the star behind SUPER is not in the sky

.segment UI_CODE
.a16
.i16

; sky_load: everything that needs a dark packet: 19.5 KB. The packet before it must be dark, too. The background's and the colour effects' own loaders
; do it, as for stage 53. sky_due is set: the next sky_frame chooses the moon or the grey and sends the words' colours.
; Changes: u_h, u_ptr, and all of the background's and the colours' state (back_room, colour_room).
sky_load:
	ldx #.loword(sky_record)
	jsl back_room
	lda #SKY_STAGE
	jsl colour_room
	UPLOAD sky_colours, UP_CGRAM, SKY_FIRST_COLOUR, SKY_COLOURS * 2
	lda #SKY_NONE
	sta sky_shown
	sta sky_star
	inc
	sta sky_due
	rts

; sky_frame: once in each frame without a room, before anything else is queued: the option may have changed, the star follows SUPER, the clouds move.
; While sky_wait counts, the tiles are not there and nothing happens. Changes: u_a, u_g to u_k, u_ptr, colour_rest.
sky_frame:
	lda sky_wait
	bne @done
	ldy #SKY_MOON
	lda set_title_plain
	beq :+
	ldy #SKY_PLAIN
:
	tya
	cmp sky_shown
	bne @change
	lda sky_due
	beq @same
	tya
@change:
	jsr colours			; without room the last picture stays, whole, for one more frame
@same:
	jsr star
	lda sky_shown
	cmp #SKY_MOON
	bne @done
	jsl back_step
	jsl back_frame
	lda #REST_ROOM			; the effects of a room that stands still: the clouds are not theirs
	sta colour_rest
	jsl colour_frame
@done:
	rts

; star: one star stands above the U of SUPER like a dot, so it is away while the word is shown. When the packet has no room the next frame tries again.
STAR_X		= 95 + SKY_LEFT
STAR_Y		= 7 + 8
STAR_PLACE	= $1C00 + STAR_Y / 8 * 32 + STAR_X / 8	; its cell in the sky's map
star:
	jsl super_look
	beq :+
	lda #1
:
	cmp sky_star
	beq @done
	pha
	ROOM_OR 1, 2, @full
	; the sky's own cell, or the one without the star
	lda 1,s
	asl
	adc #.loword(star_cells)
	sta <up_src
	lda #^star_cells
	sta <up_bank
	lda #STAR_PLACE
	sta <up_dest
	lda #2
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	pla
	sta sky_star
@done:
	rts
@full:
	pla
	rts

; colours: change to the background A (SKY_PLAIN, SKY_MOON): the edge around the words has its colour. Without room in the packet nothing happens, and
; sky_frame asks again.
; The colour behind everything belongs to the effects while they run, so only the grey sends one. Changes A, X, u_a.
TITLE_COLOURS_SIZE = 16			; colours 8 to 15: the words and their edge
colours:
	sta <u_a
	ROOM_OR 2, TITLE_COLOURS_SIZE + 2, @full
	lda menu_on
	cmp #SCREEN_TITLE		; the other screens have colours of their own there, and no edge around their words
	bne @back
	lda <u_a
	cmp #SKY_PLAIN
	beq :+
	UPLOAD title_moon_colours, UP_CGRAM, 8, TITLE_COLOURS_SIZE
	bra @back
:
	UPLOAD title_plain_colours, UP_CGRAM, 8, TITLE_COLOURS_SIZE
@back:
	lda <u_a
	sta sky_shown
	cmp #SKY_PLAIN
	bne :+
	UPLOAD title_back_colour, UP_CGRAM, 0, 2
:
	lda #0
	sta sky_due
@full:
	rts

; sky_close: the title gives the picture to the game: the colour effects no longer stand still. Keeps A, X, Y.
sky_close:
	stz colour_rest
	rts

.segment "RODATA"
star_cells:	.word $1401, $1400		; with it, and the sky beside it
sky_record:				; for back_room. The registers and colour 0 are the colour effects'
	.word KIND_SKY_STILL * 2, 0, 0, 0
	.word SKY_LEFT, 0, 0, jobs_53, 0		; its pictures are those of stage 53, SKY_STAGE
.assert * - sky_record = BACK_BYTES, error, "the record of a background"
