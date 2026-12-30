; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The rooms: what another part needs. Everything else about them stands in src/names.inc, with the rule for registers.
.ifndef ROOM_INC
ROOM_INC = 1

.global room_enter		; far. A = room, X, Y = column, row. It only notes the wish: room_step does the work. Carry clear, always
.global room_step		; far. First thing in every frame in which room_state is not 0. Carry clear: this frame is the loader's, nothing
				; else runs in it. Carry set: the room is there, the frame goes on with its step as always
.global room_set_block		; far. A = column, X = row, Y = block
.global room_dec_block		; far. A = column, X = row
.global room_state : far	; 0 = nothing is loading
.global room_number : far	; the room that is there, or that is being loaded
.global room_boss : far		; number of its boss in the original's table, 0 = none
.global room_first_cell : far	; 0: the room has filled the first 24 cells of sprite memory too, in which Quote, his weapon and the
				; display have theirs. 24: they are as they were

ROOM_ASKED	= 2		; room_state: room_enter was called
ROOM_HALF	= 4		; the first packet is on its way
ROOM_BEHIND	= 6		; ... and has the picture behind the room in it

FIRST_MAP_OBJECT = 170		; the original's place of the first object of a room's list
.endif
