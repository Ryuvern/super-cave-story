; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Added colour effects: names shared by the SA-1's side (colour.s, world.s), the main CPU's (colour_main.s) and the converter's
; tables. Include platform.inc first.
.ifndef COLOUR_INC
COLOUR_INC = 1

; ---------------------------------------------------------------- what the game sees
.global colour_boot, colour_room, colour_frame, colour_screen	; colour.s, all end in RTL
.global colour_world				; world.s: what the game says to it in each frame
.global flash_start, screen_flash, star_start, star_gone
.global colour_start, colour_vblank, colour_prime		; colour_main.s, called by the platform's main CPU program
.global colour_on, colour_soft, colour_rest, colour_layers, colour_screens, colour_zero, colour_black
.global lamps_on, lamp_at, light_x, light_y, surface_y
.global light_rises : far
.global star_x, star_y, star_state, flash_left

; colour_on: one bit per switch of the options. The other bits do nothing.
COLOUR_WATER	= $01		; tint of water, of all below the water level, the Waterway's blue
COLOUR_GRADIENTS = $02		; shading of backgrounds and skies
COLOUR_GLOW	= $04		; light of fires and screens, the dark Graveyard, the glow around the moon
COLOUR_ALL	= $07
COLOUR_STATES	= COLOUR_ALL + 1

; colour_black: not 0 = colour 0 of every look is black. The original clears its screen to black in the opening (0x40F84A) and to dark blue in play (0x410613), so
; the opening's room stands on black, and the fade's dark blue diamonds can be seen on it. The main program sets it for the opening; every game that begins clears it.
; colour_rest: what covers the room. A flash or the star goes on over the end of a fade; in a menu it stands still and is not seen.
; REST_ROOM: a menu that lets the room be seen behind it. Its effects stay, a switch shows at once, and nothing moves: fires, flash. The menu has
; sprites, so sprites are not cut out by the water: they would lie behind the level (LOOK_...: TMW).
REST_NONE	= 0
REST_FADE	= 1
REST_MENU	= 2
REST_ROOM	= 4

; lamps_on: 1 = the room's fire burns, 0 = it is out. colour_room sets it to 1, world.s looks at the fire in every frame. For a light that comes and goes
; (a teleporter's field, the wave of the Power Room): how bright it is, 0 = dark to FADE.
FADE		= 3		; lights.py has the same
FADE_PICTURES	= 3		; from one of its steps to the next

; 1 = the gradient's pattern changes in every picture: one picture reads the table of lines from its first line, the next one SCENE_SHIFT
; bytes later. 0 = both read the same, and the pattern stands still: the tables are worked out for that.
; Only the sky of the flight (rooms 71 and 78) still changes: gradient.py, MOVES.
SWAP		= 0

; ---------------------------------------------------------------- scene record: what a stage gives the effects
; Written by convert.py from the stage table, the map, the art and the profile (profiles.py). All tables of the effects lie in
; one bank that shows ROM from $8000 on and I-RAM at $3000: COLOUR_BANK, defined by convert.py.
.global colour_scenes		; address of each stage's record
.globalzp COLOUR_BANK

SCENE_LOOKS	= 0		; address of a look for each of the COLOUR_STATES states of the switches
SCENE_CALM	= 16		; the switches that may stay on while the star runs ...
SCENE_CALM_SOFT	= 18		; ... and while a soft flash does
SCENE_PRIME	= 20		; bytes of colours to set up before line 0
SCENE_SHIFT	= 22		; every second picture reads the table of lines this many bytes later
SCENE_LINES	= 24		; table of lines in ROM, 24 bits
SCENE_LINES_SIZE = 28		; ... and its bytes, LINES_BYTES at most, 0 = no gradient
SCENE_COLOUR	= 30		; number of the first colour that a look loads
SCENE_JOBS	= 32		; address of the uploads of a light layer: count, then jobs. All other pictures of layer 2 are the backgrounds'
SCENE_WORLD	= 34		; what the game has to say in each frame: WORLD_...
SCENE_BOSS	= 36		; the switches that may stay on while a boss has layer 2
SCENE_DOTS	= 38		; list of the blocks above the lava: how many, then for each its number * 2 and its entry in the map; 0 = none (lava.py)
SCENE_BYTES	= 40

WORLD_NOTHING	= 0
WORLD_DARK	= 2		; the light is where Quote is: light_x, light_y
WORLD_WATER	= 4		; the level of the water: surface_y
WORLD_FIRE	= 6		; does the fire burn: lamps_on
WORLD_FIELD	= 8		; is somebody on the way through the teleporter: lamps_on
WORLD_WAVE	= 10		; is there the wave of the Power Room: lamps_on

; A look: all that a state of the switches changes
LOOK_LAYERS	= 0		; value for TM, value for HDMAEN
LOOK_REGISTERS	= 2		; seven words, in the order of FX_BGMODE to FX_COLDATA + 2
LOOK_PALETTE	= 16		; layer 2's colours: address, 0 = they do not matter,
LOOK_COLOURS	= 18		;   and COLOUR_BANK, bytes; with lit blocks (lit.py) palettes 3 to 7: LIT_PALETTES bytes
LOOK_MOVE	= 20		; how layer 2 moves: MOVE_...
LOOK_WORK	= 22		; what the gradient hangs on, TIE_..., and what else is on, EFFECT_..., added together
LOOK_BYTES	= 24
; ... and behind it, for EFFECT_WATER
LOOK_WATER	= 24		; address of one word per map row: address of its spans of water
; ... for EFFECT_LIGHT
LOOK_LIGHT	= 24		; colours of the light layer: a set for each value n of lamps_on, at place n ^ 1: the palettes of the light's steps (a fire's 16, or one); 24 bits, then LIGHT_PALETTE
LOOK_ROUND	= 28		; bytes of a set
; ... for EFFECT_LIT the same, with LIT_PALETTES bytes for each palette, and
LOOK_NEAR	= 30		; lit blocks are on the screen when cam_x less the first word (it may be negative) is less than the second
LOOK_LIT_WATER	= 34		; with EFFECT_LIT_WATER: as LOOK_WATER

MOVE_NONE	= 0		; the backgrounds move it, or nobody
MOVE_FULL	= 2		; with the level: the light layer
MOVE_DARK	= 4		; the light map around Quote

TIE_NONE	= 0
TIE_SCREEN	= 0		; stands still: colour_room has set all that it needs
TIE_HALF	= 2		; moves up at half the camera's speed
TIE_FULL	= 4
TIE_PLAIN	= 6		; as TIE_HALF, and layer 2, a chequered pattern of two colours, goes with it
TIE_SKY		= 8		; hangs on a sky, which sinks a little when the camera rises: the backgrounds have put its rows into the packet
TIE_SURFACE	= 10		; hangs below the water level
TIES		= 12

EFFECT_NONE	= 0		; (the darkness needs no more than its registers)
EFFECT_WATER	= TIES		; windows around blocks of water
EFFECT_SURFACE	= 2 * TIES	; a window below the water level
EFFECT_LIGHT	= 3 * TIES	; a fire: a light that moves. (A screen's needs no more than its registers and its colours)
EFFECT_LIT	= 4 * TIES	; a fire that shines on lit copies of the level's blocks
EFFECT_LIT_WATER = 5 * TIES	; ... and windows around blocks of water
EFFECT_PLAIN	= 6 * TIES	; a sky without the glow around its sun: its still part once more, in the lower half of the map (convert.py, Sky)

LIGHT_EVERY	= 5		; ticks from one palette of a fire to the next (lights.py, FLICKER)
LIGHT_PALETTE	= 32		; bytes of one palette of the light layer
LIT_PALETTES	= 160		; ... of the palettes of a room with lit blocks

; ---------------------------------------------------------------- block for the vertical blank, at PKT_FX in the packet
FX_STATE	= 0		; 0 = no effects in this packet; 1 = the registers stay; bit 7 = new ones below; bit 6 = the first packet of a room
FX_ROOM		= $40
FX_LINES	= 2		; the SA-1's own: FX_PRIME_AT for a camera at 0. The two packets differ by SCENE_SHIFT
FX_SECOND	= 4		; address of line HALF_LINES in the table of lines
FX_PRIME_AT	= 6		; colours of the lines above line 0: address. Line 0 follows them
FX_PRIME	= 8		; ... and bytes
FX_WINDOW	= 10		; address in bank $40 of the window table
FX_BANDS	= 12		; ... and of the table of bands
FX_PALETTE	= 14		; layer 2's colours when they change, 24 bits; address 0 = they stay
				; ... and bytes, one byte (17)
FX_BEHIND	= 1		; packet_begin clears it with FX_STATE. For a fade beside a text box (src/ui/box_cuts.s): $21 = channel 5 writes to this register from now on, the
				;	room does not use it; bit 7 = the gradient rests on the box's lines, and colour 0 has this high byte there: $10 = the fade's dark blue, 0 = black
FX_WALL		= $40		;	... and bit 6 = the room's picture stands on layer 3 behind a boss, and channel 3 gives its colours their values line by line, from the table at its address
				;	in the packet (src/ui/behind.s, behind_light). Its first WALL_LEAD lines set the colours up above the screen
WALL_LEAD	= 32		; src/bosses/wall.py, LEAD
BEHIND_FROM	= 156		; the box's lines
BEHIND_LINES	= 64
FX_BGMODE	= 18		; from here on LOOK_REGISTERS
FX_BG12NBA	= 19
FX_BG1SC	= 20
FX_BG2SC	= 21
FX_TS		= 22
FX_TMW		= 23
FX_TSW		= 24
FX_CGWSEL	= 25
FX_CGADSUB	= 26
FX_COLDATA	= 27		; three writes
FX_ZERO		= 30		; colour 0
FX_TABLES	= 32		; a table of windows, then a table of bands: HDMA reads them where they are, see below

; HDMA channels. 0-2 belong to the platform's transfers, 3 and 4 to the interface: 3 has other layers on some lines, four registers with each
; entry of its table: TM, TS, TMW, TSW (colour_start sets that up; src/ui/ui.s, line_layers).
CH_BANDS	= $20		; 5: layer 2's scroll, both directions
CH_LINES	= $40		; 6: gradient
CH_WINDOW	= $80		; 7: window edges

; Table of lines: copied from ROM to work RAM when a room is entered, so that reading it never slows the SA-1
HALF_LINES	= 112		; it is read in two runs: one run holds 127 lines at most
LINES_AT	= $E000		; its place in bank $7E
LINES_BYTES	= 4352		; convert.py stops above this. A table goes on 8 pixels of camera past the room's limit (gradient.py:QUAKE)
LEAD		= 16		; lines in it before the first one
LINE_BYTES	= 4		; number of the colour, twice, and the colour

; Tables of the windows and of the sky's bands. Each packet has room for one of both. A picture can use the table in the
; other packet as well: while one is on the screen, the SA-1 writes the other (colour.s, "window tables").
BANDS_BYTES	= 5 * 5 + 1
FX_WALL_BANK	= FX_TABLES + 15 * 5 + 1	; with FX_WALL: the bank of its table. (Where that of the sky's bands is: no room has both)
WINDOW_BYTES	= 15 * 5 + 1	; 15 rows of blocks can be in view
WINDOW_A	= PACKET_A + PKT_FX + FX_TABLES
WINDOW_B	= PACKET_B + PKT_FX + FX_TABLES
FX_COLOUR	= FX_TABLES + WINDOW_BYTES + BANDS_BYTES	; number of the first of layer 2's colours, the same in every frame of a room
.assert FX_COLOUR + 2 <= PKT_FX_SIZE, error, "the effects' block does not fit the packet"
.endif
