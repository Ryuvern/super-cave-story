; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The one interface between the drawing (draw.s, shots.s, quote.s, the pictures) and the rest of the game. In this order: what the drawing reads of an object's
; record, the link from one object to the next, what is kept from frame to frame, the block of a room, the direct page while the drawing runs, and the macros that
; the pictures are made of.
; Everything is SA-1 code with A16, X16, D = DRAW_D. Positions are the original's: the middle of an object.
.ifndef DRAW_INC
DRAW_INC = 1

; ---- What the drawing takes from others ----
.ifndef UNIT_SHIFT
UNIT_SHIFT	= 9		; a position is in 1/512 pixel (9) or 1/1024 pixel (10): time.inc
.endif
RECORDS		= $404000	; the records of the objects; a handle is the distance from here
r_x		= 8		; 4 bytes each, as in record.inc
r_y		= 12
r_draw		= 116		; the link to the next object to draw. Those drawn first are behind. CHAIN_*
r_dir		= 40		; 1 = left, all else = right
r_frame		= 54
; The drawing's own
r_pic		= 122		; the picture: address of its word in the room's table. 0 = not known: store 0 when frame, dir or sprite changes
r_pics		= 124		; first word of the object's sprite in the table: ROOM_PICTURES
r_tile		= 126		; the loader's (slots.s). With a slot: tile word of its first cell, with palette and priority. 0 for a new object
r_sx		= 118		; only for objects that are held: the pixel where the last picture had it, for the drawing alone
r_sy		= 120
; The same for the records of Quote, his gun, his shots and the rising words, which have a bank of pictures and a loop of their own
c_x		= r_x
c_y		= r_y
c_draw		= r_draw
c_sx		= r_sx
c_sy		= r_sy
c_dir		= r_dir
c_frame		= r_frame
c_pic		= r_pic
c_pics		= r_pics
; The frame packet, as in src/platform/platform.inc
PKT_OAM_HIGH	= $0200		; behind the 128 entries
PKT_OAM_USED	= $0230
PKT_LINES	= $0C80		; 4 bytes for each entry

WINDOW_BLOCK	= $2225
WINDOW		= $6000
PACKETS_BLOCK	= 1		; both packets are in the 8 KB from $40:2000 on
IN_WINDOW	= WINDOW - PACKETS_BLOCK * $2000	; from a packet's place in bank $40 to the one in the window
BITMAP_FORMAT	= $223F		; $80: the banks from $60 on show cartridge RAM as 2 bits for each byte. Set once when the SA-1 starts
BITS		= $600000	; there: size and ninth x bit of a sprite

ENTRIES		= 128
LINE_PIECES	= 34		; of 8 pixels in a line, as in src/platform/lines.inc
IRAM		= $3000		; the direct page of everybody else
HIDDEN_Y	= $F0
SCREEN_W	= 256
SCREEN_H	= 224

; What the stack pointer points at is the last byte of the next free entry, seen in the window. From there to the same entry in
; bank $40, and to what the line manager knows of it
ENTRY		= $400000 - IN_WINDOW + 1
INFO		= ENTRY + PKT_LINES

; A link: the handle of the next object, or CHAIN_END. When one of the flags is there, CHAIN_CLOSER must be there too
CHAIN_END	= $8000
CHAIN_CLOSER	= $8000
HOLD_ACROSS	= $0001		; it moves across: it keeps its place on the screen until it is really somewhere else
HOLD_DOWN	= $0002		; it moves up or down: the same
HIT_RIGHT	= $0004		; it was hit: drawn 1 pixel to the right
HIT_LEFT	= $0008		; ... or to the left
HIT		= HIT_RIGHT | HIT_LEFT
IN_FRONT	= $0020		; priority 3 instead of 2: in front of a boss's body on layer 2 and of the level
IS_BEHIND	= $0060		; priority 1 instead of 2: behind a body with low priority
PRIORITY_FLAGS	= $0060		; moved up by 7 bits: what changes in a tile word
CHAIN_HANDLE	= $7F80

; Kept from frame to frame: the last 66 bytes of cartridge RAM. All 0 when the game starts
KEPT		= $41FFBE
; ... and for a room (turns.s clears it), behind the tables of the turning pictures: 42 bytes of draw.s, 14 of turns.s
LAST_KEPT	= $419796
DARK_ASKED	= LAST_KEPT + 42	; as in engine.inc, whose object 282 writes it
KEPT_FRAME	= KEPT + 0	; counts the frames that were drawn: draw_begin adds 1. Two halves of every class take turns by its bit 0
KEPT_FULL	= KEPT + 2	; not 0: the last frame wanted more entries than there are. 4 + 4 * those that the objects left for shots and Quote
KEPT_ASKED	= KEPT + 4	; 4 * entries that each half of each class wanted when the places were shared out last: 8 words for the worse halves, 8 for the
				; better ones. There is no class 7 here: WHO_BEHIND is one for the line manager only
; Where the table was in the last frame when the shots began and when the effects did: between them lie shots, Quote and his stars. The trails, which are
; drawn before them, leave them so many places and MORE_SHOTS more. Both are addresses in that frame's packet: only their distance means something
KEPT_SHOTS	= KEPT + 40
KEPT_EFFECTS	= KEPT + 42
MORE_SHOTS	= 8			; so many entries more than in the last frame are kept for shots and Quote ...
SHARED_MORE	= 4			; the places are shared out until so many are free besides those that the objects would take more of without sharing (draw_end)
NEW_SHOT	= 4			; ... and so many of them for a shot that was not there in the last frame, whoever else wants them (draw_more)
KEPT_LATER	= KEPT + 44	; 4 * the places that the objects leave for shots and Quote as long as there is room for all, and 4: what KEPT_FULL is when it is not 0
MORE_FLOOR	= KEPT + 46	; not kept: the stack pointer may not be below this after an object that draw_more has given a place
MORE_NEED	= KEPT + 48	; not kept
FRONT_MOVED	= MORE_NEED	; from draw_front to draw_end: 4 * the interface's sprites that lie behind the drawing's now, 0 when they stay at the lower end
KEPT_COUNT	= KEPT + 50	; how many shots there were in the last frame: when there are more now, NEW_SHOT of MORE_SHOTS stay for them
KEPT_BEHIND	= KEPT + 52	; 4 * the entries from the first shot to the last number in the last frame: the pool's small things (src/pools/draw.s) leave so many, and MORE_SHOTS more
KEPT_TURN	= KEPT + 54	; draw_half of the frame that left KEPT_ASKED: which half was the better one (share_out)
; Not kept, but the direct page is full: how far the large pictures of the room reach
draw_reach_x	= KEPT + 36
draw_reach_y	= KEPT + 38
QUOTE_KEPT	= 4		; entries that are his in every frame, for his gun and himself: the caller leaves them until draw_player
; Pictures that are shown in part (cuts.s): the engine writes both (engine.inc has them too), a room that begins makes them 0
CUT_ANY		= KEPT + 56	; not 0: there may be some
CUT_LIST	= KEPT + 58	; the handles of up to 4 objects, 0 = free

HALF_PIXEL	= 1 << (UNIT_SHIFT - 9)	; in a place without its lowest byte

; The word that the line manager gets for each entry of the table (at INFO): the object's handle and its class, 0 to 6 (WHO_* in src/platform/platform.inc).
; TURN: which half of its class it belongs to; it is a bit of the handle, so every second record is of the other half
DRAW_CLASSES	= 7
ACTOR		= 3		; from this class on: enemies, a boss's parts, their shots, Quote and his. What is below it gives way first
ACTORS_MORE	= 4		; draw_more: scenery and items leave so many of the places that were kept for shots to these; effects get none
TURN		= $0080

; ---- The main zone: here every ordinary picture is drawn as it is, without a look at the edges ----
; An ordinary picture has its parts from 16 pixels left of and above the middle to 8 right of it and 1 (8x8: 8) below it.
; Its bytes in the table count from the middle: x + LEFT, y + UP.
LEFT		= -16
UP		= 16
ZONE_W		= 232
ZONE_H		= 256
ORDINARY_REACH	= 24		; no part of such a picture ends further from the middle

; ---- The block of a room (rooms.s, made by pictures.py): what draw_begin takes ----
ROOM_BANK	= 0		; high byte: bank of its pictures; low byte: 2 when 16x16 is the usual size, else 0
ROOM_LOOP	= 2		; its loop there
ROOM_LARGE	= 4		; pictures at or behind this address in the table are large
ROOM_ACROSS	= 6		; how far they reach from the middle
ROOM_DOWN	= 8
ROOM_MOST	= 10		; bytes: 4 * the entries that every object has to find free, 4 * the most entries of a picture. Large pictures with more
				; entries than the first one says look for themselves (LARGE)
ROOM_USUAL	= 12		; $AAAA: every entry is 16x16 until a picture says otherwise; 0: 8x8
ROOM_SPRITES	= 14		; how many; then for each its number and the first word of its pictures. r_pics comes from SPRITE_TABLES

; ---- Direct page: 128 bytes from DRAW_DP on. Nothing in it is kept from frame to frame ----
; It is the lower end of the SA-1's stack, which the line manager borrows as well: $3680-$36FF, seen with D = $3600. The drawing has it
; from draw_begin until draw_lines is over. Whoever is called in between has 256 bytes of stack, and page $3000 is not touched. D goes to DRAW_D
; once before draw_begin and back once after draw_lines. The first 12 bytes are used inside one call only.
DRAW_D		= $3600
DRAW_DP		= $80
; DRAW_VAR: the next two bytes of the drawing's part of the direct page get this name
.macro DRAW_VAR name
	name = DRAW_VAR_AT
	DRAW_VAR_AT .set DRAW_VAR_AT + 2
.endmacro
DRAW_VAR_AT .set DRAW_DP
; Inside one call
DRAW_VAR draw_stack		; the SA-1's own stack pointer meanwhile
DRAW_VAR draw_scratch
draw_sx		= draw_scratch	; place in the zone of the object that is drawn
DRAW_VAR draw_corner
DRAW_VAR draw_before		; the stack pointer before a picture that is at an edge
DRAW_VAR draw_gy		; 4 bytes when draw_objects begins: draw_p is behind it
DRAW_VAR draw_p
draw_count	= draw_p + 1	; the word in front of a picture is loaded into draw_p. Then this is 4 * its entries, because draw_packet's lower byte is 0
; From here on: from draw_begin to the end of draw_lines
DRAW_VAR draw_packet		; the packet in bank $40
.assert draw_packet = draw_p + 2, error, "draw_count"
DRAW_VAR draw_corner_x
DRAW_VAR draw_corner_y
draw_who	= draw_corner_x		; for draw_sprite: class, and the turn as in the word above. draw_objects changes both
draw_size	= draw_corner_y		; for draw_sprite: 2 = 16x16, 0 = 8x8
DRAW_VAR draw_cam_x		; the camera's place * 2 (* 4), so that x - this = pixels in the zone * 2
DRAW_VAR draw_cam_y		;   less 1, because carry is clear there
DRAW_VAR draw_large_floor	; the stack pointer may not be below this before a large picture
DRAW_VAR draw_priority		; what the sprites of this object need, else 0
DRAW_VAR draw_held_x		; the camera's exact place, less 3/4 pixel, as the zone counts, without its lowest byte (HELD in loop.inc)
DRAW_VAR draw_held_y
DRAW_VAR draw_low_x		; its lowest byte, in the upper half
DRAW_VAR draw_low_y
DRAW_VAR draw_floor		; the stack pointer may not be below this after an object; $FFFF = come back to draw_special in any case
DRAW_VAR draw_last		; an object may not go below this: what is left belongs to those that come later
DRAW_VAR draw_bits		; from the stack pointer / 4 to the entry's bits
DRAW_VAR draw_half		; bit 7: this frame's turn; bit 0: the places are shared out; upper byte: X of draw_begin
DRAW_VAR draw_large		; ROOM_LARGE
DRAW_VAR draw_far_x		; as draw_cam_x and _y, but to the first place beside the screen that is far (loop.inc, FAR_PLACES), less 1
DRAW_VAR draw_far_y
DRAW_VAR draw_lost		; objects that found no room in this frame
DRAW_VAR draw_most		; ROOM_MOST
DRAW_VAR draw_room		; the loop's address, 3 bytes
DRAW_VAR draw_room_bank
draw_usual	= draw_room_bank + 1	; one byte: what the two bits of a free entry are, 2 or 0
DRAW_VAR draw_special		; where a picture goes on when the stack pointer is below draw_floor: draw_next, but for a picture at an edge
DRAW_VAR draw_next		; FULL_NEXT or SHARED_NEXT
DRAW_VAR draw_real_floor	; draw_last + the entries that every object has to find free; $FFFF when the places are shared out
DRAW_VAR draw_at		; the stack pointer for the next entry, between two calls
.assert DRAW_VAR_AT - DRAW_DP <= 64, error, "The drawing's part of the direct page"
; Only while the places are shared out: 4 * entries. 2 * class, + 16 for the half that stays longer
draw_left	= DRAW_DP + 64	; so many it may still have
draw_asked	= DRAW_DP + 96	; what it had at the beginning, + what it wanted and did not get. Less draw_left that is what it wanted in all
; There is no class 7, so four words are free. draw_left's are 0: a door of a sprite never finds what it asks for (loop.inc)
draw_hidden	= draw_asked + 14	; entries that nobody saw and that were given back: without sharing they would take places
draw_group	= draw_asked + 30	; place of an object's half of its class in the two tables
DOOR		= 7

; The beginning of every bank of pictures (loop.inc, DRAW_LOOP)
FULL_BEGIN	= 2
FULL_NEXT	= 5
FRAME_PASSED	= $003136		; sh_clock of the platform: 0 as long as less than 58 % of this frame are used. Behind that no picture comes in the frame that asks for it
; UNLESS_FULL limit, where: goes there when this frame has passed so many marks (1: 58 %, 3: 66 %, 115,400 cycles). DB = any. Changes A
; The comparison build (STEPS = 50, src/join/build.sh) has longer frames than the game, and nothing waits in it, as with CLOCK_STANDS in src/main/clock.inc
.macro UNLESS_FULL limit, where
	.ifdef STEPS
	STANDS .set STEPS = 50
	.else
	STANDS .set 0
	.endif
	.if .not STANDS
	lda f:FRAME_PASSED
	cmp #limit
	bcs where
	.endif
.endmacro
UNBORN_ROW	= 12		; nothing yet, its picture in the next frame: an object that was made after the objects' turn (create_object)
SHARED_BEGIN	= 14
LOOP_KNOWN	= 17
SHARED_NEXT	= 20

; ---- What pictures.py writes. A = place of the picture, carry clear ----
; Each macro pushes one entry, first its tile word and then its place, so S goes down by 4. Afterwards A is the place of this entry, and the next delta counts from
; there. FIRST: its first entry; carry is clear already. ALSO: each one behind it. Both change A alone
.macro FIRST tile, delta	; one entry: 16 cycles
	pea tile
	adc #delta
	pha
.endmacro
.macro ALSO tile, delta		; 18
	pea tile
	clc
	adc #delta
	pha
.endmacro
; The same for a picture that lies where a slot or a turning cell has put it: X = the tile word of its first cell. Both change A; ALSO_X changes X too, to the
; tile word that it pushes, and draw_p
.macro FIRST_X delta
	phx
	adc #delta
	pha
.endmacro
.macro ALSO_X step, delta	; step from the last tile word
	.if step > 0 && step <= 4
	.repeat step
	inx
	.endrepeat
	.elseif step < 0 && step >= -4
	.repeat -(step)
	dex
	.endrepeat
	.elseif step <> 0
	sta <draw_p
	txa
	clc
	adc #step & $FFFF
	tax
	lda <draw_p
	.endif
	phx
	clc
	adc #delta
	pha
.endmacro
; MARKS bits: some entries of the picture are not of the size that is usual in the room: they get these bits, all the same. MARK place, 0 = the entry filled
; last. MARKED ends it. 26 cycles for one entry, 6 for each more. One entry with each store: the view at BITS takes 16 bits only in the emulators and in
; the manual, the FXPak Pro writes the first of the two entries. A word for two of them would take 23 cycles, and 8 to 11 for two more.
; MARKS changes A, X and leaves A at 8 bits; MARKED makes it 16 bits again
.macro MARKS bits
	tsc
	lsr
	lsr				; carry is set
	adc <draw_bits
	tax
	sep #$20
	.a8
	lda #bits
.endmacro
.macro MARK place
	.assert .asize = 8, error, "one entry with each store"
	sta f:BITS + place,x
.endmacro
.macro MARKED
	rep #$20
	.a16
.endmacro
; DONE_SMALL: the end of a picture with one entry, of 8x8, where 16x16 is usual: DRAWN in loop.inc writes its bits. Else as MARKS 0, MARK 0, MARKED, DONE class, 1
.macro DONE_SMALL class
	jmp .ident(.sprintf("marked_%d", class))
.endmacro
; DONE: the end of a picture: back into the loop, to the place for this class (one entry) or for so many entries: on to the next object.
.macro DONE class, count
	.if (count) = 1
	jmp .ident(.sprintf("draw_%d", class))
	.else
	tya
	.if class
	ora #class
	.endif
	tsx
	jmp .ident(.sprintf("info_%d", count))
	.endif
.endmacro
; PICTURE: in front of every picture is a word: 2 * its class and the flags, then 4 * the number of its entries. The room's table names the label.
; count: the entries, + NARROW_*
ENTRIES_OF	= $3F
CLASS_OF	= $0E		; in the word
NARROW		= -8		; where parts begin, from the middle:
NARROW_LEFT	= $80		;   none left of this, so the middle may come so near to the left edge,
NARROW_RIGHT	= $40		;   none right of the middle, so that may go up to the right edge
.macro PICTURE name, class, count
	.align 2			; a jump to an odd address costs a cycle more
	.byte 2 * (class) | (count) & (::NARROW_LEFT | ::NARROW_RIGHT), 4 * ((count) & ::ENTRIES_OF)
	PICTURE_ENTRIES .set (count) & ::ENTRIES_OF
	PARTS_NOW .set 0
name:
.endmacro
; DOORSTEP: the same word for a row that is no picture but leads somewhere else: class DOOR, and in place of a count n = 0, or 1 + the slot whose picture is shown
; (SHARED). The loop tells a door from a picture by it (`none`, careful_door)
.macro DOORSTEP n
	.align 2
	.byte 2 * ::DOOR, 4 * (n)
.endmacro
; LARGE: a picture that can reach over an edge although its middle is in the zone. corner_x, corner_y: its upper left corner from
; the bytes in P. It is drawn as it is when x is from x_low on and below x_high and y from y_low on and below y_high (0 = no such
; limit); else edge_large finds out what of it is on the screen. One with more than EVERY_ONE entries first asks if they are free, but not
; where LARGE_ASKS is 0 (small.inc).
EVERY_ONE	= 4		; every object finds so many entries free, or as many as the ordinary pictures of the room need (ROOM_MOST)
LARGE_CHECKED	= 5		; bytes of the question
LARGE_ASKS	.set 1
.macro LARGE name, class, count, corner_x, corner_y, x_low, x_high, y_low, y_high
	.local data, edge, straight, check
	.align 2
	.if LARGE_ASKS && ((count) & ::ENTRIES_OF) > ::EVERY_ONE
check:
	jmp large_check
	.align 2
	.endif
data:
	.word .loword(straight), .loword(corner_x), .loword(corner_y)
edge:
	ldx #.loword(data)
	jmp edge_large
	PICTURE name, class, count
	.if LARGE_ASKS && ((count) & ::ENTRIES_OF) > ::EVERY_ONE
	tsx
	cpx <draw_large_floor
	bcc check
	.assert * - name = LARGE_CHECKED, error, "large_check goes on here"
	clc
	.endif
	.if x_low || x_high
	ldx <draw_sx
	.endif
	.if x_low
	cpx #x_low
	bcc edge
	.endif
	.if x_high
	cpx #x_high
	bcs edge
	.endif
	.if y_low
	cmp #(y_low) << 8
	bcc edge
	.endif
	.if y_high
	cmp #(y_high) << 8
	bcs edge
	.elseif y_low || !x_high
	clc
	.endif
straight:
.endmacro
STUB		= 8		; the edge code is so many bytes before the picture,
DATA		= STUB + 6	; ... and the three words of LARGE so many

.endif
