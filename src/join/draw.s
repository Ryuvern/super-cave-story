; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Between the main program and the sprites (src/sprites): what src/main calls and the drawing does not have under that name or with those registers.
; All far, A16, X16, D = DRAW_D ($3600), DB = 0.
;	draw_begin	the drawing's, and the bits of the interface's sprites
;	draw_camera	the drawing wants the camera's exact place, and cam_x and cam_y are whole pixels: it is reckoned here from the player's own numbers.
;			build.sh gives the drawing's own routine the name draw_camera_exact
;	draw_first	the link to the first object with a picture, for draw_objects. Set here, because nothing else is called in between
.include "engine.inc"
.include "player.inc"
.export draw_begin, draw_camera, draw_first, exact, scan_camera : far
.import draw_begin_table, ffront_bits : far, drawn : far, draw_camera_exact

CORNER		= 8 * 2			; the drawing counts as the engine does: a tile's middle at 16 * its number, 8 pixels less than the platform. In half pixels

.segment "MAINRAM"			; the page of GAMEIRAM is full
draw_first:	.res 2
exact:		.res 4			; the camera's exact place

.segment "DRAWCODE"
.a16
.i16

; draw_begin: In: as the drawing's (src/sprites/draw.s): A = the packet, X = entries that the objects leave for the interface and for what is drawn
; after them, Y = the room's block of pictures. Changes A, X, Y, drawn, the window, and the drawing's page.
; The drawing's own (build.sh names it draw_begin_table) fills the packet's table of bits for all 128 entries. The interface's
; sprites are in the table already, from entry 0 up: their bits go back in, before draw_end moves them (src/join/sprites.s).
draw_begin:
	jsl draw_begin_table
	lda #1
	sta f:drawn			; for sprites_end
	jml ffront_bits

; draw_camera: In: nothing in the registers; the camera's place comes from the player's own numbers, with its part of a pixel:
; cam_x_at, cam_phase, lean_x and view_x across, cam_y_at and lean_y down.
; Out: draw_first, exact, and the drawing's words for the camera. Changes A, X, Y. scan_camera: the same without draw_first
draw_camera:
	lda f:RECORDS + r_draw		; record 0 stands before the first one
	sta draw_first
scan_camera:				; for the search behind the frame (sprites_scan): the camera once more
	lda cam_x_at
	clc
	adc cam_phase
	sta exact
	lda cam_x_at + 2
	adc #0
	sta exact + 2
	lda lean_x			; in a scene the picture stands beside the camera's place (src/player/lean.s)
	asl a
	clc
	adc exact + 1			; a room is less than 32768 pixels wide: the highest byte is 0
	sta exact + 1
	; The level is shown at view_x. While the camera's fine adjustment settles, view.s has shown the phase of the step before, and the
	; sum above can lie just beyond that pixel: then it is the nearest place inside of it, or all objects would jump against the level
	lda view_x
	asl a
	eor exact + 1
	and #$FFFE
	beq @inside
	lda view_x
	asl a
	cmp exact + 1
	bcs @left_edge			; the sum is left of the pixel
	inc a				; right of it: its right edge
	ldx #$00FF
	bra @shown_place
@left_edge:
	ldx #0
@shown_place:
	sta exact + 1
	txa
	sep #$20
	.a8
	sta exact
	rep #$20
	.a16
@inside:				; down it is simpler: Y = the two lowest bytes, X = the place in half pixels, A the same across
	lda cam_y_at
	xba
	sep #$20
	.a8
	lda exact			; both lowest bytes
	rep #$20
	.a16
	tay
	lda lean_y
	asl a
	clc
	adc cam_y_at + 1
	sec
	sbc #CORNER
	tax
	lda exact + 1
	sec
	sbc #CORNER
	jml draw_camera_exact
