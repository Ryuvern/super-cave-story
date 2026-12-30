; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Whom the camera goes with in which script: room, event, how many people; then for each his place in the room's list, the number of his face (0: he does not speak, 255: he speaks without
; one), half his width and half his height in pixels; BETWEEN as his width: the picture stands with the middle between Quote and him in its own, and does not go with him.
; A fifth number: he has a walk that ends beside our picture, and the picture goes there slowly while he walks: the PAN of that number at the end of this file. Only scripts in which somebody who walks, speaks or acts would come near our picture's edge or leave it.
; The numbers follow from what the original does in these scripts.
	CAST 1, 601, 2		; Pens1
	WHO 188, 9, 8, 8
	WHO 193, 0, 8, 8
	CAST 1, 620, 4		; Pens1
	WHO 195, 1, 8, 8
	WHO 194, 7, 8, 8
	WHO 193, 18, 8, 8
	WHO 192, 10, 8, 12
	CAST 1, 625, 4		; Pens1
	WHO 194, 7, 8, 8
	WHO 193, 18, 8, 8
	WHO 195, 1, 8, 8
	WHO 192, 10, 8, 12
	CAST 1, 634, 2		; Pens1
	WHO 194, 7, 8, 8
	WHO 193, 0, 8, 8
	CAST 2, 503, 1		; Eggs
	WHO 196, 255, 12, 12
	CAST 6, 502, 1		; Weed
	WHO 190, 0, 8, 8, 1
	CAST 10, 320, 1		; Sand
	WHO 331, 25, BETWEEN, 8
	CAST 11, 104, 1		; Mimi
	WHO 192, 9, 8, 8, 2
	CAST 11, 111, 1		; Mimi
	WHO 192, 9, 8, 8, 2
	CAST 14, 400, 1		; Barr
	WHO 176, 5, 20, 12
	CAST 14, 1000, 3		; Barr
	WHO 177, 15, 8, 8
	WHO 174, 6, 8, 8
	WHO 176, 5, 20, 12
	CAST 24, 703, 3		; Pens2
	WHO 188, 7, 8, 8
	WHO 187, 9, 8, 8
	WHO 186, 2, 8, 8
	CAST 28, 200, 2		; Frog
	WHO 181, 5, 20, 12
	WHO 179, 15, 8, 8
	CAST 33, 200, 4		; Jenka1
	WHO 189, 5, 20, 12
	WHO 178, 13, 8, 8
	WHO 188, 0, 8, 8
	WHO 187, 0, 8, 8
	CAST 33, 201, 3		; Jenka1
	WHO 189, 5, 20, 12
	WHO 178, 13, 8, 8
	WHO 190, 0, 8, 8
	CAST 35, 500, 4		; Gard
	WHO 179, 21, 12, 16
	WHO 182, 14, 20, 12
	WHO 184, 7, 8, 8
	WHO 180, 11, 8, 8
	CAST 36, 94, 3		; Jenka2
	WHO 180, 14, 20, 12
	WHO 181, 0, 8, 8
	WHO 178, 13, 8, 8
	CAST 37, 600, 2		; SandE
	WHO 173, 14, 20, 12
	WHO 171, 15, 8, 8
	CAST 44, 310, 1		; MazeS
	WHO 177, 255, 20, 12
	CAST 44, 320, 2		; MazeS
	WHO 177, 14, 20, 12
	WHO 180, 19, 8, 8
	CAST 44, 600, 2		; MazeS
	WHO 178, 5, 20, 12
	WHO 180, 19, 8, 8
	CAST 46, 150, 1		; Drain
	WHO 180, 25, 8, 8, 3
	CAST 47, 200, 2		; Almond
	WHO 177, 255, 8, 12
	WHO 178, 0, 8, 8
	CAST 47, 450, 2		; Almond
	WHO 197, 25, 8, 8
	WHO 187, 24, 8, 8
	CAST 47, 1000, 3		; Almond
	WHO 197, 19, 8, 8
	WHO 199, 16, 8, 8
	WHO 201, 21, 12, 16
	CAST 52, 500, 1		; EggX2
	WHO 179, 10, 8, 12
	CAST 59, 200, 1		; lounge
	WHO 180, 255, 8, 8
	CAST 59, 250, 1		; lounge
	WHO 184, 255, 8, 12
	CAST 68, 500, 2		; Ring3
	WHO 176, 2, 8, 8
	WHO 175, 15, 8, 8
	CAST 85, 95, 1		; Hell42
	WHO 176, 0, 8, 8
	CAST 87, 1000, 1		; Ballo1
	WHO 172, 0, 8, 8
	CAST 92, 500, 2		; Ballo2
	WHO 172, 5, 20, 12
	WHO 176, 25, 8, 8
; Such walks: the pixels of the room at which they begin and end
pans:
	PAN 1, 240, 62
	PAN 2, 896, 686
	PAN 3, 130, 273
