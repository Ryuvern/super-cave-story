; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the buttons mean: the bits of pad_held and pad_pressed. Everybody asks for these names and never for a button of the controller: which button has which
; meaning is the player's choice (the options' page "Controls", src/ui/controls.s), and the platform turns one into the other where it reads the controller
; (pads.inc). Where a value is a button's own bit it is that of layout 2.
; Included by the parts that ask for buttons: main.inc, ui.inc, player.inc, weapons.inc.
.ifndef BUTTONS_INC
BUTTONS_INC = 1
BUTTON_JUMP	= $8000			; also "yes, this one" and "go on"
BUTTON_FIRE	= $4000			; also "go on"
BUTTON_ITEMS	= $0040			; the list of weapons and items, open and shut
BUTTON_MAP	= $2000
BUTTON_PAUSE	= $1000			; START, always: the pause (src/ui/pause.s), open and shut
BUTTON_PREVIOUS	= $0020			; the weapon before this one ...
BUTTON_NEXT	= $0010			; ... and the one after it
BUTTON_BACK	= $0080			; in menus and lists "away from here", and "no". A button of its own (layout 1), or together with BUTTON_FIRE on one
BUTTON_FREE	= $0008			; a button that does nothing. Only the page "Controls" looks at it
BUTTONS_GO_ON	= BUTTON_JUMP | BUTTON_FIRE | BUTTON_BACK	; what a text waits for, and what leaves a picture that only stands there
BUTTON_OTHER	= BUTTON_MAP		; held beside the "Yes" of a save disk: the list of saved games opens, to save in another place
BUTTON_ERASE	= BUTTON_MAP		; in the title's list of saved games: erase the file, or the counter's record
.endif
