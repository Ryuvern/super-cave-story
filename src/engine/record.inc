; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; THE record of an object, 128 bytes: engine, objects, drawing, weapons and scripts all use this one, by the names of its fields, so a field can stand at
; any place in it.
;
; Two of them share a page, so everything that reads one through D is assembled twice: with HALF = 0 for the lower record of a page and
; HALF = 128 for the upper one. D is the page in both, so no access pays for a crooked direct page. In such a file the fields are
; e_x ...; r_x ... is the distance from the record's start, for `f:RECORDS + r_x,x`. Every field costs the same, wherever it is.

RECORD_SIZE	= 128

.macro FIELD name, size
	.ident(.concat("r_", name)) = FIELD_AT
	.ifdef HALF
	.ident(.concat("e_", name)) = FIELD_AT + HALF
	.endif
	FIELD_AT .set FIELD_AT + (size)
.endmacro
FIELD_AT .set 0

; The walks (step.s, pass.s, after.s)
FIELD "link",	2	; D of the next object that is awake; with bit 15: LINK_* (what to do on the way there)
FIELD "page",	2	; for the first walk: only D
FIELD "go",	2	; entry of the table `acts` for the next one
FIELD "act",	2	; the same for this one
FIELD "x",	4	; the middle, as in the original, in 1/512 pixel (time.inc, UNIT): 16 bits of it from the second byte on reach over any room
FIELD "y",	4
FIELD "box_x",	2	; No wall changes anything while x and y stay in here. x and y from their second byte on;
FIELD "box_w",	2	; box_y is one less than the first good y. box_w = 0: test again
FIELD "box_y",	2
FIELD "box_h",	2	; 0 when e_mode is not 0: its height follows from the mode then
FIELD "mode",	2	; MODE_*: what else belongs to the box
FIELD "floor",	2	; low word of the y where it stands; for some modes of something else
FIELD "low",	2	; MODE_SAME_*: the lowest bytes of x and y at which the box holds. While it rests: the next one of rest_hits
FIELD "touch",	2	; walls: TOUCH_*
FIELD "bits",	2	; the original's bits (npc.tbl and the map)
FIELD "shape",	2	; SHAPE_*: from the hit box and the size
; What an object works with
FIELD "xspeed",	2
FIELD "yspeed",	2
FIELD "dir",	2	; DIR_*. After a change: PICTURE_CHANGED (show.inc)
FIELD "state",	2
FIELD "timer",	2
FIELD "timer2",	2
FIELD "animtimer", 2
FIELD "damage",	2
FIELD "hp",	2
FIELD "frame",	2	; after a change: PICTURE_CHANGED or NEXT_PICTURE
FIELD "hit_front", 2	; hit box from the middle. SHAPE_VAST: divided by 256
FIELD "hit_top",	2
FIELD "hit_back",	2
FIELD "hit_bottom", 2
FIELD "span_x",	2	; front + back and top + bottom, + the player's part - 1
FIELD "span_y",	2
FIELD "xmark",	4	; places that many types note: where it began, where it is going
FIELD "ymark",	4
; Read less often
FIELD "next",	2	; handles: the list of all objects in its order. Record 0 is both ends of it
FIELD "prev",	2
FIELD "type",	2	; bit 15: it is gone
FIELD "shaking",	2	; steps left
FIELD "shake_next", 2
FIELD "damage_shown", 2
FIELD "parent",	2	; handle, 0 = nobody
FIELD "exp",	2
FIELD "flag",	2
FIELD "event",	2
FIELD "sounds",	2	; when hurt, at death
FIELD "size",	2	; 0 to 3
FIELD "place",	2	; its place in the original's list, + OBJECT_RESTS
FIELD "behind",	2	; the drawing's chain: handle of the one before it, or NOT_DRAWN
; From here on each kind of object has its own names, 12 bytes: OWN_FIELDS, then OWN "name", size for each. A name counts for all types, so it
; begins with that of its own; they cannot overlap, and one too many stops the build.
FIELD "own",	2
FIELD "own_2",	2
FIELD "own_4",	2
FIELD "own_6",	2
FIELD "own_8",	2
FIELD "own_10",	2
; The drawing's (src/sprites/draw.inc has the same places, and src/join/agree.s compares them); show.inc and list.s set them
FIELD "draw",	2	; link to the next object to draw, with that one's flags: HOLD_*, HIT_* ...
FIELD "sx",	2	; nobody else's: where a held object is on the screen
FIELD "sy",	2
FIELD "pic",	2	; its picture: PICS + 4 * frame, + 2 to the left; 0 = the drawing works it out
FIELD "pics",	2	; first picture of its sprite in this room, 0 = the room has none
FIELD "tile",	2	; tiles that were loaded for this object alone: tile word of the first one. Until its first turn: the next one with UNBORN_ROW (born_first)
.assert FIELD_AT = RECORD_SIZE, error, "The record has 128 bytes"

OWN_SPACE	= 12
OBJECT_RESTS	= $8000	; bit of e_place: it rests, the walks leave it out
REST_UNSEEN	= $8000	; bit of e_go while it rests: it is so far from the screen that rest.s has taken it out of the drawing's chain (list.s, seen)
NOT_DRAWN	= 2	; e_behind: not in the chain. r_draw + 2 is r_sx of record 0, which nobody reads: who sets flags need not ask
UNBORN_ROW	= 12	; e_pic of an object that had no turn yet: the drawing leaves it out until walk_act takes it away (born_first). As in src/sprites/draw.inc
.macro OWN_FIELDS
FIELD_AT .set r_own
.endmacro
.macro OWN name, size
FIELD name, size
.assert FIELD_AT <= r_own + OWN_SPACE, error, "This type has too many fields of its own"
.endmacro

; Directions as NXEngine numbers them. The original's 0, 1, 2 (left, up, right), which scripts and maps use, are 1, 2, 0 here; 3 (down)
; and more are the same
DIR_RIGHT	= 0
DIR_LEFT	= 1
DIR_UP		= 2
DIR_DOWN	= 3

MODE_RESTS	= 0	; with TOUCH_FLOOR in e_touch: it stands and does not fall into the floor in each step (FALL in engine.inc).
			; e_floor = how far it would have fallen; less than 0 when the box is only this one place; 0 = it does not rest, no walls count for it.
			; Without TOUCH_FLOOR, 0 is the plain box
			; The others are the index of a table in pass.s
MODE_AT_FLOOR	= 2	; exactly on the floor, not touching it: y has to stay the same
			; MODE_SAME_*: the last test, tile by tile, holds for exactly the same place, x and y to their lowest bytes:
MODE_SAME_FREE	= 4	;	nothing happens there
MODE_SAME_HANGS	= 6	;	a ceiling puts it down to e_floor, while it does not fall
MODE_SAME_STANDS = 8	;	a floor puts it up to e_floor, while it does not rise
MODE_SAME_PUSHED = 10	;	a wall puts it aside: e_floor is the low word of its new x
MODE_SAME_X	= 12	; just beside a wall on its right: nothing happens in the whole box while x stays the same
			;	e_floor = the height of the box
MODE_WALL_LEFT	= 14	; it flies into a wall on its left: x = e_floor in the whole box, e_low half pixels high
MODE_WALL_RIGHT	= 16	;	on its right; just beside it, x = e_floor, it does not touch
MODE_ON_FLOOR	= $8000	; it falls into a flat floor each step, which puts it back
FALLS_INTO	= 3 * PIXEL / 256	; ... no further than this: the height of its box

; Bits of e_touch: the two that are asked most come first for `bit e_touch`
TOUCH_FLOOR	= $8000	; the original's 8
TOUCH_LEFT	= $4000	; 1: a wall on its left
TOUCH_RIGHT	= $0001	; 4
TOUCH_UP	= $0002	; 2
TOUCH_SLOPE_L	= $0010	; $10: a floor that rises to the right ($56, $57)
TOUCH_SLOPE_R	= $0020	; $20: to the left ($54, $55)
TOUCH_WATER	= $0100	; $100
TOUCH_CURRENT	= $0200	; $1000, $2000, $4000, $8000: the four bits from here on, left, up, right, down
TOUCH_CURRENTS	= 15 * TOUCH_CURRENT
TOUCH_RISING	= TOUCH_FLOOR | TOUCH_SLOPE_R
TOUCH_FALLING	= TOUCH_FLOOR | TOUCH_SLOPE_L

; Bits of e_bits, as the original has them
BIT_SOFT	= $0001	; pushes the player softly
BIT_PASS_44	= $0002	; tiles $44 are no wall for it
BIT_NO_WALLS	= $0008
BIT_BOUNCY	= $0010
BIT_STOPS_SHOTS	= $0004
BIT_SHOOTABLE	= $0020
BIT_HARD	= $0040
BIT_FRONT_ONLY	= $0080	; hurts only the player who runs into it
BIT_TOUCH_EVENT	= $0100
BIT_TALK_EVENT	= $2000

; Bits of e_shape. make_kinds.py sets them for the hit box of npc.tbl, object_hit_box for another one
SHAPE_BIG	= $4000	; size 3: the walls test 3 x 3 tiles, not 2 x 2
SHAPE_NO_FLOOR	= $0001	; the quick way for a flat floor does not hold for this hit box
SHAPE_NO_WATER	= $0002	; nor the one for water all around
SHAPE_VAST	= $0004	; too large for contact in 16 bits
SHAPE_BROAD	= $0010	; reaches further than most: the walk has to ask in the wider window (REACH_X, not REACH_NARROW)
SHAPE_LONG	= $0008	; too large or too small for mixed.inc: more than 8 pixels to one side from its middle; size 3: less than 4,
			; or more than 16 (upwards that does not matter)
