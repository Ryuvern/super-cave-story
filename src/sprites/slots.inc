; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the loader (slots.s) and the turning pictures (turns.s) share with the pictures and the tables of loads.py.
; Most of these names are places in tables that loads.py writes: a name that begins with LOADS_, NEAR_, SLOT_, TURN_, TC_, TK_, TG_, SD_ or LIST_ is an offset in the
; table that its heading names, unless the line says something else.
.ifndef SLOTS_INC
SLOTS_INC = 1
.p816

; ---- A room (loads.py): places in the bank of the segment SPRITELOADS
LOADS_NEEDS	= 0		; in the bank of ROOM_NEEDS: a byte for each type of object: number of its line, 0 = it needs nothing
LOADS_LINES	= 2		; 8 bytes each: near sprites that it needs (2 words), 2 * its number in LOADS_MANY or $FFFF, 0
LOADS_MANY	= 4		; 6 bytes each: so many near the screen, then its near sprites (2 words); 0 = the end
LOADS_NEAR	= 6		; NEAR_* of each near sprite
LOADS_SLOTS	= 8		; SLOT_* of each slot
LOADS_SHARED	= 10		; slots that all copies share, $FFFF = the end
LOADS_BANK	= 12		; bank of the room's pictures
LOADS_HIDES	= 14		; near sprites that do not come while the room's boss is near the screen (2 words)
LOADS_TURN_SLOTS = 18		; TURN_SLOTS of the room
LOADS_BYTES	= 20

; What has not to be in memory at the same time: near sprites (2 words of bits), slots (3 words)
IN_WAY_NEAR	= 0
IN_WAY_SLOTS	= 4		; without NEAR_OWN
NEAR_WAY	= 0		; IN_WAY_*
NEAR_JOBS	= 10		; its jobs, and their end
NEAR_JOBS_END	= 12
NEAR_OWN	= 14		; slots in its place of objects that show it when there are many of them (3 words)
NEAR_TURNS	= 20		; the cells of turning pictures in its place, a bit each (2 words)
NEAR_BYTES	= 32
SLOT_TILE	= 0		; its first tile
SLOT_VRAM	= 2		; the same as a place in VRAM
SLOT_WAY	= 4		; IN_WAY_*
SLOT_SHARED	= 14		; 1: all copies show its picture; 2: it gives way to a boss's parts, and to near sprites
GIVES_WAY	= 2
SLOT_BYTES	= 16

; ---- The turning pictures of a room (turns.s, loads.py: turn_lines). ROOM_TURNS has a word for each room
TURN_LINES	= 0		; TC_* of each cell: first the homes of all kinds, then those that only near sprites use
TURN_CELLS	= 2		; 2 * how many
TURN_HOMES	= 4		; 2 * how many of them are homes
TURN_LISTS	= 6		; TK_* of each key
TURN_KEYS	= 8		; 2 * how many
TURN_LENDS	= 14		; LENT_LOW | LENT_HIGH when the shots' cells stand behind the others, else 0
TURN_TAKEN	= 10		; quarters of these cells that something else has for ever: 8 * cell + 2 * quarter, $FFFF = the end
TURN_SLOTS	= 12		; a word for each slot of the room: the cells in its place (homes only), a bit each. 0 = none has any
TC_TILE		= 0
TC_NEAR		= 2		; near sprites that use it (2 words)
TC_SLOTS	= 6		; slots (3 words)
TC_BYTES	= 16
TK_LIST		= 0		; what has to be sent
TK_GROUP	= 2		; its kind: TG_*
TK_ROW		= 4		; for the pictures of objects: 2 * its row's place in the sprite's table, + 1 when it is not the same to both sides
TK_BYTES	= 8
TG_FIRST	= 0		; 2 * its first key and its last one
TG_LAST		= 2
TG_SIZE		= 4		; 2 * so many cells for each picture, 0 = a quarter of one
TG_BIT		= 6		; a bit for the size (turn_full)
TG_WORD		= 8		; palette and priority
TG_FIRST_ONE	= 10		; not 0: it need not leave anything of the vertical blank for others
TG_CELLS	= 12		; several cells: where a picture can lie: 2 * the number of each cell, $FFFF = the end
TG_HOMES	= 14		; one cell or a quarter: 2 * its first home and the one behind the last
TG_HOMES_END	= 16
TURN_KEYS_MOST	= 40		; the last one stands for what never turns
TURN_CELLS_MOST	= 30
; In rooms with few places for a rising word the last six cells of the list are the shots' (weapon.s): 5 to 7 and 16 to 18. Turning pictures have them only
; while they are lent: a slot that nobody has stands for each run in TC_SLOTS, and its bit in slots_used is set as long as the run is the shots' own
LENT_CELLS	= 6
LENT_LOW	= $4000		; the bits in the third word of slots_used, and in turn_lent
LENT_HIGH	= $8000
LOW_CELLS	= $0007		; the same two runs as the shots count their cells (weapon.s): bit 0 = cell 5
HIGH_CELLS	= $3800
KEY_DOWN	= 2		; the keys of the rising words are the same in all rooms: two each. LEVEL UP is 0
KEY_EMPTY	= 4
KEY_WORDS_END	= 6
; What code of a picture and turns.s, which it calls, say to each other (TURN_EFFECT, QUOTE_PICTURE in small.inc)
TURN_READY	= 9		; the code goes on so many bytes behind the word with the key
TURN_QUOTE	= $8000		; in place of a key: drowned Quote, in his own cell

; ---- A sprite in a room
SD_FRAMES	= 0		; rows of its table
SD_LEFT		= 2		; It can be seen when its place in the zone + SD_LEFT is below SD_WIDE
SD_WIDE		= 4
SD_UP		= 6
SD_HIGH		= 8
SD_NEAR		= 10		; its bit among the near sprites (2 words), 0 = it is never loaded whole
SD_WHOLE	= 14		; then its table
SD_SLOT		= 16		; its table for an object with a slot, 0 = it never has one
SD_ROWS		= 18		; for each row: what has to be sent (2 words)
SD_WORD		= 20		; palette and priority
SD_DOOR		= 22		; its table that leads to the loader
SD_COLOURS	= 24		; what its slot brings along: a list (LIST_*) of colours that the room's palettes do not have or that others change; 0 = none
SD_USES		= 26		; type of object, list of slots that it may take (2 * number, $FFFF = the end); behind the last type $FFFF, the list for all others

; What has to be sent for a picture
LIST_COST	= 0
LIST_BYTES	= 2		; 8 * jobs
LIST_MORE	= 4		; the next part, for a picture that does not fit into a frame; 0 = this is all
LIST_JOBS	= 6		; as in the packet, but the place counts from the slot's first tile

; A picture of a boss's part that comes and goes (src/bosses/make_looks.py, in the bosses' bank)
COMES_SPRITE	= 0		; SD_* of the sprite
COMES_ROW	= 2		; the row of its table, + 2 to the left. Behind it COMES_PICTURE of src/bosses/drawing.inc
SPARE		= 1		; + this in part_row: the part has the slot, but layer 2 shows it. The rows lie at even places

; Rows at the beginning of every bank of pictures (loop.inc)
NO_ROW		= 8		; nothing to see
ASLEEP_ROW	= 10		; ask the loader

WHOLE		= $8000		; in r_tile: the object shows a near sprite. No tile word of a slot has this bit: it would be upside down

NEAR_MOST	= 32
SLOTS_MOST	= 40
WAYS_MOST	= 12		; so many objects at once may ask for the slots that give way (39: the gaudis)

; ---- What is kept, in bank $40. All of it belongs to the loader; the pictures read slot_owner and slot_row
.global sprites_kept : far
slot_owner	= sprites_kept			; handle of the object, 0 = free
slot_shown	= slot_owner + 2 * SLOTS_MOST	; list of the picture that is there, 0 = none
slot_row	= slot_shown + 2 * SLOTS_MOST	; place of that picture in the room's tables
slot_sprite	= slot_row + 2 * SLOTS_MOST	; SD_* of its sprite
SLOTS_KEPT	= 8 * SLOTS_MOST
.endif
