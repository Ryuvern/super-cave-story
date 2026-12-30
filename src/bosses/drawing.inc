; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Numbers that the bosses' three files of the drawing share: draw.s (which part, where), picture.s (sprites), body.s (layer 2).
; It needs no other file, so that it goes with engine.inc as well as with platform.inc;
; draw.s and body.s compare its numbers with their owners'.
; All of these files: SA-1, A16, X16, D = $3000, DB = $41, where the parts are. The window belongs to the drawing.
.ifndef BOSS_DRAWING_INC
BOSS_DRAWING_INC = 1

; r_look: what a part looks like
LOOK_PICTURE	= $00FF		; the look's number: LOOK_<BOSS>_<NAME> of looks.inc (make_looks.py) + the original's frame
LOOK_BODY	= $0100		; it is the body on layer 2: the part that looks.txt names. The names have it already
LOOK_FLASH	= $0400		; the picture of a hit: the body's other colours

; ---- The parts, in their own bank
PART_AT		= $3000		; offset of the parts in bank $41
PART_BYTES	= 128
PARTS_ALL	= 20
; Free fields of a part, for the drawing alone: its place in the last picture, and pictures until it counts as standing
still_x		= 26		; r_floor, r_low, r_span_x, r_span_y. More in draw.s, SHOWN
still_y		= 28
was_x		= 64
was_y		= 66
part_x		= 8		; as in record.inc
part_y		= 12
part_row_to	= 68		; r_xmark. Part 0 of a boss with a row on the floor: the column of the room up to which it reaches, 0 = there is none. Those who stand there set it
part_dir	= 40
part_type	= 80
part_draw	= 116
part_sx		= 118
part_sy		= 120
part_pic	= 122
part_look	= 124		; r_look
part_tile	= 126		; r_tile, the loader's
part_shows	= 102		; both are the loader's (src/sprites/slots.s): 0 when the part is not on the screen
part_row	= 88		; r_parent: the picture that comes and goes that is there for it
SPARE		= 1		; + this: layer 2 shows the part, which has a slot. As in src/sprites/slots.inc
ROW_LENT	= 1		; in part_row, sprites_part's answer (src/sprites/slots.s has the same number): it shows what is in another part's slot. No place of COMES_* is 1
STILL_PICTURES	= 4

DRAWN_FRAMES	= $41FFBE	; KEPT_FRAME of src/sprites/draw.inc: counts the frames, and draw_begin was before the boss
; ---- What the drawing keeps for the room's boss: behind the frame's own variables
LAYER_VARS	= $3A40
BL_AT .set LAYER_VARS
.macro BL_VAR name, bytes
	name = BL_AT
	BL_AT .set BL_AT + (bytes)
.endmacro
BL_VAR bl_layer, 2		; his layer in boss_layers, 0 = he is sprites only
BL_VAR bl_pictures, 2		; his pictures - 16
BL_VAR bl_shares, 2		; not 0: the room has a picture of its own on layer 2, and gets the layer back when no body is on the screen and no fight is on
BL_VAR bl_has, 2		; ... and he has it now
BL_VAR bl_fight, 2		; ... and keeps it until he is gone, also while no body is on the screen: he sets it when the fight begins, and clears it
BL_VAR bl_places, 8		; what is in the map: number of the picture and bank of its map, for each of the places one above the other
BL_VAR bl_last, 2		; 2 * the place that was shown last
BL_VAR bl_shown, 2		; the row of the body that was shown last
BL_VAR bl_tint, 2		; its colours, as in BODY_TINT
BL_VAR bl_late, 2		; how often a picture or its colours had to wait for the next frame
BL_VAR bl_lines, 2		; a boss sets it: so many lines of the body are shown, the upper ones. 0 = all
BL_VAR bl_row, 2		; this picture's row in bodies_N, 0 = no body
BL_VAR bl_kind, 2		; BODY_MIXED, BODY_LOW
BL_VAR bl_body_x, 2		; where the body is shown
BL_VAR bl_body_y, 2
BL_VAR bl_bands, 2		; 8 * how many
BL_VAR bl_band, 8 * 6		; BAND_*: sorted by their lines
BL_VAR bl_high, 2		; not 0: something with high priority is on layer 2
BL_VAR bl_dirty, 2		; ... and bl_strips has to be cleared
BL_VAR bl_top, 2		; its box on the screen: (first line + 1) * 256, (line behind the last + 16) * 256: a sprite that meets it has its y + 16 between them
BL_VAR bl_end, 2
BL_VAR bl_from, 2		; the lines of the last free picture that layer 2 shows
BL_VAR bl_to, 2
BL_VAR bl_after, 2		; the first sprite of the boss, in bank $40: those before it are drawn later
BL_VAR bl_behind, 2		; bl_kind until the body's turn: what is drawn before it is behind it
BL_VAR bl_box, 8			; while bl_behind is not 0: the body's box on the screen: left, right, first line, the one behind the last
BL_VAR bl_free_w, 2		; the columns of the last free picture that layer 2 shows on some of its lines
BL_VAR bl_first, 2		; the drawing's place in the table before his sprites
BL_VAR bl_sets, 2		; the colours of his sprites: a list of make_looks.py, 0 = the room's do
BL_VAR bl_colours, 2		; which of them are loaded: COLOURS_ROOM, COLOURS_BOSS, COLOURS_FLASH
BL_VAR bl_flash, 2		; 1 = one of this picture's parts wants COLOURS_FLASH
BL_VAR bl_wait, 2		; pictures until the room gets its colours back, when nothing of him is to be seen
BL_VAR bl_clear, 2		; LAYER_CLEAR on this picture's screen, for sprites that lie wholly in it, as lift compares them: first line + 16 and first column, less 1
BL_VAR bl_clear_w, 2		; how many columns a sprite can begin at
BL_VAR bl_clear_h, 2		; 256 * so many lines, 0 = there is no such box
BL_VAR bl_number, 2		; the free picture that is drawn: its number in LAYER_FREE
BL_VAR bl_lender, 2		; the last part of this drawing whose own slot has its picture that comes and goes, 0 = none (part 0 is not said)
BL_VAR bl_over, 4		; the sprites that `behind` has put behind the body: 256 * (line of the uppermost + 16), of the lowest; + something. $FFFF, 0 = none
BL_VAR bl_hides, 2		; the word for the line manager of a sprite that is hidden behind him: its class, and the half of it that stays longer in this frame
BL_VAR bl_strips, 2 * 28	; for each 8 lines of the screen: the leftmost and the rightmost pixel of what is high there. $00FF = nothing
BL_VAR bl_body_end, 2		; while what stands side by side on the floor (row of looks.txt) is on the screen: bl_end without it, or 1 = nothing else is high. 0 = it is not
BL_VAR bl_mark, 2		; the drawing's place in the table behind the objects: only what comes later is in front of that row
BL_VAR bl_was, 2		; in a room on layer 2: WAS_BYTES * how many pictures of him that can be on his layer have sprites in the table
BL_VAR bl_was_at, 6 * 4		; ... of each: WAS_X, WAS_TOP, WAS_END. 4 of them
BL_VAR bl_cuts, 2		; ... and CUT_BYTES * how many of his sprites' pictures lie behind the body and over decoration
BL_VAR bl_cut_at, 12 * 2	; ... of each: 2 of them
BL_VAR bl_edges, 2		; the strips of the room that his layer shows (edges of looks.txt): their list, 0 = none
BL_VAR bl_rows, 4		; ... and how far the row on the floor is in the map, for the one at the left and the one at the right: a column of the room, in pixels
BL_VAR bl_open_at, 2		; the windows of open_table in this packet
LAYER_VARS_END	= BL_AT
WAS_X		= 0
WAS_TOP		= 2
WAS_END		= 4
WAS_BYTES	= 6
CUT_X		= 0
CUT_Y		= 2
CUT_FROM	= 4
CUT_TO		= 6
CUT_FINE	= 8		; 2 * how many pixels it is right of a block's edge
CUT_PICTURE	= 10		; bl_number - 1
CUT_BYTES	= 12
.assert WAS_BYTES = 6 .and CUT_BYTES = 12, error, "bl_was_at and bl_cut_at"
.assert LAYER_VARS_END <= $3B80, error, "BOSS_OWN of bosses.inc begins there"
boss_lines	= bl_lines + $4000	; as the bosses' own routines see it: in the window
boss_fights	= bl_fight + $4000

BANDS_MAX	= 6
BAND_TOP	= 0
BAND_END	= 2
BAND_H		= 4
BAND_V		= 6

; ---- Direct page, while a picture is made
bd_part		= $B8		; the part, as an offset
bd_look		= $BA
bd_x		= $BC		; the corner of its view box on the screen, pixels, signed
bd_y		= $BE
bd_free		= bd_look	; in boss_picture, once the look is known: PICTURE_FREE of the picture that is drawn, 0 = not on layer 2
; ... and what the drawing leaves free between two calls: nothing survives draw_objects or a part
bt_0		= $C0
bt_1		= $C2
bt_2		= $C4
bt_3		= $C6
bt_4		= $C8
bt_5		= $CA
bt_6		= $CC
bt_7		= $CE

; ---- Tables of make_looks.py, bank of BOSSDATA
PICTURE_RIGHT	= 0		; the picture's word in the room's table, 0 = no picture
PICTURE_LEFT	= 2
PICTURE_X	= 4		; bytes: its middle from the corner, right and left
PICTURE_Y	= 6
PICTURE_FREE	= 7		; number in the list of LAYER_FREE, from 1 on; 0 = never on layer 2
PICTURE_COMES	= $40		; ... + this: the sprite comes and goes in this room; PICTURE_RIGHT and PICTURE_LEFT are places of COMES_*
COMES_PICTURE	= 4		; COMES_SPRITE and COMES_ROW stand in src/sprites/slots.inc, for the loader; this is the row in the table for an object with a slot
PICTURE_FLASH	= $80		; ... + this: the picture of a hit has the same tiles as the plain one, in COLOURS_FLASH
PICTURE_X0	= 8		; what its sprites cover, from the corner: first column, the one behind the last, the same for the lines
PICTURE_X1	= 10
PICTURE_Y0	= 12
PICTURE_Y1	= 14
PICTURE_SHIFT	= 4		; 16 bytes

COLOURS_ROOM	= 0		; bl_colours. Three rows of each palette lie one behind the other
COLOURS_BOSS	= 1
COLOURS_FLASH	= 2
COLOURS_STAY	= 250
SETS_COST	= 0		; a list of colours: bytes with JOB_COST for each job, the last place in the job list that has room, 6 * jobs, then for each: where the rows are, first colour, bytes of one
SETS_LAST	= 2
SETS_COUNT	= 4
SETS_JOBS	= 6

BODY_W		= 0		; 0 = nothing is shown
BODY_H		= 2
BODY_X0		= 4		; its corner from the part's
BODY_Y0		= 6
BODY_MAP	= 8
BODY_PICTURE	= 10		; its number + 1, and in the high byte the bank of the map
BODY_TINT	= 12
BODY_SENT	= 14		; bytes of tiles behind the map, and:
BODY_MIXED	= $8000		; some of its tiles have low priority, others high
BODY_LOW	= $4000		; all have low priority
BODY_ASKS	= $2000		; when a block in front meets one of the targets, `other_body` is shown in its place

LAYER_BODIES	= 0		; rows of bodies: look * 32, + 16 with LOOK_FLASH
LAYER_JOBS	= 2		; what boss_start loads
LAYER_PART	= 4		; offset of the part that has the body
LAYER_ROWS	= 6		; bytes of one map
LAYER_PLACES	= 8		; 2 * places in the map
LAYER_SHARES	= 10		; the room with a picture of its own, $FFFF = none
LAYER_SENT	= 12		; where tiles behind a map go
LAYER_LINES	= 14		; first line of each place, 4 words
LAYER_STARTS	= 22		; BODY_PICTURE of what the first map has there, 4 words
LAYER_RUN	= 30		; colours: from, to, bytes
LAYER_RUN_2	= 36
LAYER_BANK	= 42		; of the colours
LAYER_FREE	= 44		; rows of free pictures - 8: width, height, first line and FREE_*
LAYER_EMPTY	= 46		; lines that are empty in the map's right half: the first one, how many
LAYER_OUTLINES	= 50		; what a body covers: a word for each of its rows, like bl_strips, from its corner
LAYER_CLEAR	= 52		; a box of the room without blocks that stand in front of things: left, the edge behind it on the right, the same for the lines, in pixels
LAYER_SHADES	= 60		; the three colours of the room's picture on layer 3, with its map behind them, and their bank
LAYER_EDGES	= 64		; the strips of the room that his layer shows, 0 = none
LAYER_ROW	= 66		; what stands on the floor side by side: its line in the room; its height
LAYER_OPENS	= 70		; which pixels of his inside and his legs are seen between moving doors: a list with two words for each row of bodies, a group of tables and its bank in both bytes; 0 = no such
LAYER_FEET	= 76		; the windows that cut the floor's edge out of him: for each column of the room that his corner may have FEET_LINES lines of two pieces, first and last column; 0 = none; and their bank, in both bytes
LAYER_FEET_LINE	= 80		; the first of these lines in the room
FEET_LINES	= 4
FEET_WIDE	= 528
LAYER_LEG	= 72		; the part that is the first leg
LAYER_LEG_X	= 74		; where it hangs furthest to the left, from the body's corner to the left
OPEN_EDGES	= 0		; of a group: the first column and the last one that any window of it has, + OPEN_BESIDE
OPEN_LOW	= 2		; the first column of his low tiles in the lines that the legs reach, and the one behind the last
OPEN_LINES	= 4		; then for each place of the legs a table: for each of its lines first and last column of two pieces, + OPEN_BESIDE; the first one behind the last = no pixel
OPEN_PLACES	= 7
OPEN_BESIDE	= 16		; the tables begin so many columns left of the body's corner,
OPEN_ABOVE	= 4		; so many lines above it,
OPEN_HEIGHT	= 58		; and have so many lines
OPEN_TABLE	= 4 * OPEN_HEIGHT
STRIP_LINE	= 0		; one of LAYER_EDGES, the lowest first: its line in the room; bit 15 = the list ends
STRIP_LINES	= 2
STRIP_MAP	= 4		; its first line in the map, for the camera at the left; + 2: at the right
STRIP_ROW	= 8		; its entries with the row that stands on the floor, STRIP_WIDE bytes for 8 lines, 0 = none stands there
STRIP_EDGE	= 10		; the first of its lines that has an edge
STRIP_BYTES	= 12
STRIP_WIDE	= 2 * 80
FREE_LINE	= $00FF
FREE_RIGHT	= $0400		; it is in the map's right half
FREE_HAS_MATE	= $0200		; another one is beside it in the map, so it has to be whole on the screen

L2_MAP		= $3400		; video memory: 64 x 32 entries
L2_SCREEN	= $35		; the same as BG2SC
PICTURE_SCREEN	= $1C		; ... and of a room's own picture beside a boss (BOSS_PICTURE_MAP of src/backgrounds/convert.py)
L2_EMPTY	= $0100		; horizontal offset at which layer 2 shows the right half
.endif
