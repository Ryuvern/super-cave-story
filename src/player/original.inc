; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The original's picture and our own rests, for the lean (lean.s) and for a camera that a script turns to somebody who is seen already (view.s).
MARGIN		= 24			; pixels between him and the picture's edge
MARGIN_DOWN	= 8			; above and below him
T_REST		= 75 * STEPS / 50	; nobody walks or speaks for so long: back to Quote
WHOLE_W		= 320			; the original's picture
WHOLE_H		= 240
SPARE_W		= (WHOLE_W - SCREEN_W) / 2	; so much more it shows on each side
SPARE_H		= (WHOLE_H - SCREEN_H) / 2
NOBODY		= $FFFF
GOES_HOME	= $FFFF			; cam_cast: no script has him, but the lean is not 0 yet

CORNER		= 8			; view_x and view_y count so much more than an object's x and y
EDGE		= 8			; pixels of the room's edge that never show
HALF_HIS	= 8			; half of whoever the script's camera is on
; Our picture shows him with his margin when it begins at most so many pixels beside the place that has him in the middle
SHOWS_X		= SCREEN_W / 2 - MARGIN - HALF_HIS
SHOWS_Y		= SCREEN_H / 2 - MARGIN_DOWN - HALF_HIS

highest		= by
.global original_x, original_y	; lean.s: where the original's picture begins when ours stands at A: SPARE_W or SPARE_H more on either side, but inside of the room. Pixels of the room as view_x counts. Near; change A, by

; cam_held (view.s): how the picture stands while a script's camera goes elsewhere. Unlike the original's it does not move to somebody whom it shows already
HOLDS		= $0001			; it stands at hold_x, hold_y. The lowest bit: others ask for it by lsr
LEAVES		= $0002			; for this script (stills in lean.s): it stands although he whom it shows leaves it
STILL		= $0004			; the same: it stands at one place whatever the script does with its camera, until he has the controls
WAITS		= $0008			; the camera is on a mark for a place, and the script may put somebody there
TIGHT		= $0010			; the two do not fit in with their margins: he may be as near to the edge as he is
ASKED		= $8000
