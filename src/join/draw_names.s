; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Names of the drawing (src/sprites) that others need. draw.inc and engine.inc name the same things with other values, so no file can
; include both: this one has the drawing's numbers, agree.s the engine's, and the linker compares them.
.p816
.include "draw.inc"
.export KEPT_FRAME : far
; For the bosses' parts (src/bosses/draw.s, picture.s), which have D = $3000: the drawing's page with long addresses
.macro SEEN_FAR name, what
	name = DRAW_D + what
	.export name : far
.endmacro
SEEN_FAR d_stack, draw_stack
SEEN_FAR d_sx, draw_sx
SEEN_FAR d_gy, draw_gy
SEEN_FAR d_cam_x, draw_cam_x
SEEN_FAR d_cam_y, draw_cam_y
SEEN_FAR d_held_x, draw_held_x
SEEN_FAR d_held_y, draw_held_y
SEEN_FAR d_low_x, draw_low_x
SEEN_FAR d_low_y, draw_low_y
SEEN_FAR d_at, draw_at
SEEN_FAR d_bits, draw_bits
SEEN_FAR d_usual, draw_usual
SEEN_FAR d_half, draw_half
SEEN_FAR d_left, draw_left
SEEN_FAR d_group, draw_group
; one_known: far. Object Y, which is part of no chain, at draw_sx, draw_gy (d_sx, d_gy): through the loop of
; the room's pictures, as draw_objects for a single one.
; Its link (r_draw) is the end of a chain, so the loop comes back through draw_objects_done, which puts S and DB back and returns. D = DRAW_D. FAR
.export one_known : far
.segment "DRAWCODE"
.a16
.i16
one_known:
	phb
	tsc
	sta <draw_stack
	pea .loword(^RECORDS * $0101)
	plb
	plb
	lda <draw_room_bank
	sta <draw_corner + 2		; not in draw_p: a third byte there is draw_packet's, which has to stay 0 for draw_count
	lda #LOOP_KNOWN
	sta <draw_corner
	lda <draw_at
	tcs
	jml [DRAW_D + draw_corner]
.export drawn_records, drawn_x, drawn_link, drawn_last, drawn_unborn
drawn_unborn	= UNBORN_ROW
.export drawn_cuts : far
drawn_cuts	= CUT_ANY
.export drawn_dark : far
drawn_dark	= DARK_ASKED
.export drawn_page : far = DRAW_D, drawn_frames : far = KEPT_FRAME
.assert CUT_LIST = CUT_ANY + 2, error, "engine.inc has them beside each other"
drawn_records	= RECORDS
drawn_x		= r_x * 65536 + r_y * 256 + r_dir
drawn_link	= r_draw * 65536 + r_pic * 256 + r_pics
drawn_last	= r_frame * 65536 + r_sx * 256 + r_tile
