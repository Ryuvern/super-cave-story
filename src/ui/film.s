; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The two films that need no room, and the end of the opening:
; - The opening (0x40F730): the game itself runs in a room, with that room's script and figures. Here is only what ends it: a button or the
;   time, then a moment of black, then the title.
; - The falling island (<XX1, 0x40DB70): a window of 160x80 points in a black screen, with the counter's display above it. Layer 2 is the sky,
;   layer 1 the trees, the island is six sprites between them. Lists of layers for the lines above and below the window hide what is outside it.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.include "snes.inc"
.include "film_gen.inc"
.export film_step, film_draw, film_sprites, island_open, opening_frame
.import title_open, draw_clock, fade_reset

OPENING_STEPS	= 500			; it ends by itself after so many
OPENING_BLACK	= 25 - 3		; the original waits half a second. The title needs three steps until its light goes on
ISLAND_STEPS	= 900
ISLAND_LANDS	= 751			; <XX10001: the last step is the one with number 750
ISLAND_X	= 116			; original 148
ISLAND_Y	= 44			; ... 52 in the first step: above the window
WINDOW_TOP	= 72
WINDOW_LINES	= 80
CELL_ISLAND	= CELL_TILE 64
PAL_ISLAND	= 3
ISLAND_ATTR	= CELL_ISLAND | PAL_ISLAND << 9 | 2 << 12	; behind layer 1's trees, before layer 2
LAYERS_BLACK	= $04			; layer 3 only
FILM_SKY_AT	= FREE_MEMORY		; its pictures when they are unpacked
FILM_SKY_MAP_AT	= FILM_SKY_AT + FILM_SKY_BYTES
FILM_TREES_AT	= FILM_SKY_MAP_AT + FILM_SKY_MAP_BYTES
FILM_TREES_MAP_AT = FILM_TREES_AT + FILM_TREES_BYTES
FILM_ISLAND_AT	= FILM_TREES_MAP_AT + FILM_TREES_MAP_BYTES
.assert FILM_ISLAND_AT + FILM_ISLAND_BYTES <= FREE_MEMORY_END, error, "the film's pictures"

SCREEN_VARS 0
SCREEN_VAR film_time, 2			; steps that were done
SCREEN_VAR film_fall, 2			; how far the island has come down, in 1/512 points
SCREEN_VAR film_wait, 2			; not 0: the room's own packet comes first
SCREEN_VAR film_ready, 2		; 1 = its pictures have to be sent, 2 = they are, and it is on the screen
SCREEN_VAR film_black, 2		; not 0: only the black behind the opening
.export film_ready : far
.segment "BWREST" : far
film_lands:	.res 2			; the parameter of <XX1

.import fade_full : far, load_light : far, main_covers : far
.segment UI_CODE
.a16
.i16

; UNPACK name: the next picture. In: Y = where to. Out: Y = behind it. Changes A, X, u_j, u_k
.macro UNPACK name
	ldx #.loword(name)
	jsl unpack_free
.endmacro

; ---------------------------------------------------------------- the opening

; menu_opening_open: at power-on, instead of the title: the opening's room and script. In the frames that follow the game runs as always. Ends in RTL.
; Changes: everything that a new game sets (host_opening), film_time, menu_next.
.export menu_opening_open : far
menu_opening_open:
	lda #0
	sta film_time
	jsl host_song			; silence
	jsl host_opening
	lda #SCREEN_OPENING
	sta menu_next
	rtl

; menu_opening_over: right after it: its first step ends it, as the button does. The way from the pause to the title. Ends in RTL. Keeps X, Y.
.export menu_opening_over : far
menu_opening_over:
	lda #OPENING_STEPS
	sta film_time
	rtl

; opening_frame: first in each frame of the opening: does it end? menu_frame calls it like the opener of a screen and has taken menu_next, so it must
; be set again. menu_on stays 0 while the opening runs, and so the frame is the game's.
; Changes: film_time, menu_next; at the end all that black_open changes.
opening_frame:
	lda <step50
	beq @on
	lda film_time
	cmp #OPENING_STEPS
	bcs black_open
	inc
	sta film_time
	lda <pad_held
	bit #BUTTON_JUMP
	bne black_open
@on:
	lda #SCREEN_OPENING
	sta menu_next
	rts

; black_open: the opening is over: a black, silent screen for a moment, then the title. The opening's script stops, and its fade ends. Changes u_b, u_c,
; u_d.
black_open:
	jsl host_event_stop		; its script waits for ever
	jsr fade_reset
	PUT 0, film_ready		; no island
	lda #0
	jsl host_song
	lda #0
	jsl fscreen_set
	lda #OPENING_BLACK
	bra open

; ---------------------------------------------------------------- the falling island

; menu_island_open: <XX1. In: A = 0 it falls until the end, 1 it comes to rest. host_answer comes when the film is over. The fade covers the screen then,
; and layers 1 and 2 and sprite palette 3 have lost the room: the game's two scripts go on with <TRA at once.
.export menu_island_open : far
menu_island_open:
	sta film_lands
	lda #SCREEN_FILM
	sta menu_next
	rtl

; island_open: the opener of the film's screen: menu_frame calls it in the frame after <XX1. Changes u_b, u_c, u_d.
island_open:
	jsl load_light			; behind the fade the screen stays dark blue until the film is there whole, else it is dark for a moment
	pha
	jsl fscreen_set
	pla
	cmp #SLOW
	bcc :+
	lda #1				; this packet still sets up the room that the script has left at once
	sta main_covers
:
	lda #1
	sta film_wait
	sta film_ready
	dec
; open: the screen of both films. In: A = film_black: frames that are only black, 0 = the island. Changes u_b to u_d.
open:
	pha
	lda #SCREEN_FILM
	jsr menu_open
	pla
	sta film_black
	PUT 2, menu_alone		; neither a room nor the title's sky
	lda #0
	sta film_time
	sta film_fall
	ldx #UI_MAP_ROWS
	jsr menu_clear
	jmp status_forget

; film_step: a step of the film: the black before the title counts down, or the island falls. When the film is over it closes the screen and answers the
; script. Changes: u_a to u_g, u_ptr.
film_step:
	lda film_black
	beq @island
	dec
	sta film_black
	bne @done
	jmp title_open
@island:
	lda film_ready
	cmp #2
	bne @done
	; the island that lands falls slower and slower in three stretches and then rests; the other one keeps its first speed
	ldx #0				; how fast it falls
	ldy #ISLAND_STEPS
	lda film_lands
	beq :+
	ldy #ISLAND_LANDS
:
	tya
	cmp film_time
	beq @over
	lda film_lands
	beq @fall
	lda film_time
:
	cmp f:@until,x
	bcc @fall
	inx
	inx
	bra :-
@fall:
	lda film_fall
	clc
	adc f:@speed,x
	sta film_fall
	MORE film_time
@done:
	rts
@over:
	jsr menu_close			; with the colours of the text
	bcs @done			; no room: again in the next step
	lda fade_state			; the film has cleared the map of the fade before it: its blue comes back with this packet, and the next room behind it
	cmp #FADE_DONE
	bne :+
	jsl fade_full
	bra @blue
:
	lda #$80
	jsl fscreen_set
@blue:
	lda #0
	sta menu_alone
	jsl host_answer
	rts
@until:		.word 350, 500, 600, $FFFF	; <XX10001: before this step ...
@speed:		.word 51, 25, 12, 0		; ... it falls so far in each step, in 1/512 points

; film_draw: the first time it sends all pictures; from then on, in each frame, the counter's display and the table of layers that cuts the window out
; of the black. Changes: u_c, u_f, u_g, u_j, u_k, where the layers stand (cam_x, cam_y, bg2_x, bg2_y).
film_draw:
	lda film_black
	beq :+
	rts
:
	lda film_wait
	beq :+
	dec
	sta film_wait
	rts
:
	lda film_ready
	dec
	beq :+
	lda #15
	jsl fscreen_set
	jmp @lit
:
	ldy #.loword(FREE_MEMORY)	; the pictures lie packed in the ROM, in this order in memory
	UNPACK film_sky
	UNPACK film_sky_map
	UNPACK film_trees
	UNPACK film_trees_map
	UNPACK film_island
	UPLOAD FILM_SKY_AT, UP_VRAM, VRAM_BG2_CHR, FILM_SKY_BYTES	; this packet is slow or dark: there is room for all
	UPLOAD FILM_SKY_MAP_AT, UP_VRAM, VRAM_BG2_MAP, FILM_SKY_MAP_BYTES
	UPLOAD FILM_TREES_AT, UP_VRAM, VRAM_BG1_CHR, FILM_TREES_BYTES
	UPLOAD FILM_TREES_MAP_AT, UP_VRAM, VRAM_BG1_MAP, FILM_TREES_MAP_BYTES
	UPLOAD FILM_ISLAND_AT, UP_VRAM, VRAM_OBJ_CHR + CELL_ISLAND * 16, FILM_ISLAND_BYTES
	UPLOAD film_colours, UP_CGRAM, 2 * 16, FILM_COLOURS_BYTES
	UPLOAD film_island_colours, UP_CGRAM, 128 + PAL_ISLAND * 16, FILM_ISLAND_COLOURS_BYTES
	UPLOAD film_colours, UP_CGRAM, 0, 2				; black behind everything
	stz cam_x			; where the layers stand. The next room has its own places for them
	stz bg2_x
	stz bg2_y
	lda #.loword(-8)		; the trees are between two rows of their layer
	sta cam_y
	PUT 2, film_ready
	lda #0
	sta main_covers
@lit:
	jsr draw_clock
	; three stretches of lines, each with the layers that are seen there: above the window, the window, and what is below it
	lda #3 * 5 + 1
	jsl farena_take
	bcs @dark			; cannot be: nobody else uses the packet now
	lda #0				; TS, TMW, TSW, and the end of the table
	sta f:BWRAM + 3,x
	sta f:BWRAM + 8,x
	sta f:BWRAM + 13,x
	sta f:BWRAM + 14,x
	lda #WINDOW_TOP | LAYERS_BLACK << 8	; so many lines, and the layers on them
	sta f:BWRAM,x
	lda #WINDOW_LINES | LAYERS_ALL << 8
	sta f:BWRAM + 5,x
	lda #1 | LAYERS_BLACK << 8
	sta f:BWRAM + 10,x
	lda #0
	sta f:BWRAM + 2,x
	sta f:BWRAM + 7,x
	sta f:BWRAM + 12,x
	txa
	clc
	adc #PKT_WINDOW
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_LAYERS_BIT
	sta f:BWRAM + PKT_HDMA,x
@dark:
	rts

; film_sprites: the island, six sprites in two rows, as far down as it has fallen. Changes: u_a.
film_sprites:
	lda film_wait			; from the packet on that brings its pictures
	ora film_black
	bne @done
	lda film_fall
	xba				; / 512
	and #$00FF
	lsr
	clc
	adc #ISLAND_Y
	sta <u_a
	ldx #(@cells_end - @cells) - 6
@cell:
	phx
	lda f:@cells + 2,x
	clc
	adc <u_a
	tay
	lda f:@cells + 4,x
	pha
	lda f:@cells,x
	tax
	pla
	jsl fsprite16
	pla
	sec
	sbc #6
	tax
	bpl @cell
@done:
	rts
@cells:	; x, lines below the island's upper edge, tile and attributes
	.repeat 6, i
	.word ISLAND_X + (i .mod 3) * 16, (i / 3) * 16, ISLAND_ATTR + i * 2
	.endrepeat
@cells_end:
