# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The neutral song file: what a song is, as plain facts, without a word about how a driver stores or plays it.

A song is a dictionary (JSON on disk). All times are ticks of the song, counted from its first tick; all levels and pitches are the numbers
that the sound chip gets, because they are what can be compared with a recording of the chip.

	format    1
	name, title
	tick_us   length of a tick in microseconds, a multiple of 125
	loop, end the song plays from 0 to `end`, then goes on at `loop`
	echo      null, or {"ms", "feedback", "volume": [left, right], "filter": [8 numbers]}: what the echo unit has when the song starts
	room      [[tick, {"feedback" | "volume" | "filter": value}], ...]: changes of the echo during the song
	sounds    [{"name", "file", "bytes", "loop": first looped sample or null}]: the samples, in the order of their numbers. A sound is always the whole row of
	          blocks that the chip reads. "back" (absent: the loop): the sample at which a held note begins again when it comes back behind a sound effect or a
	          pause; for a sound whose loop begins with a block that leans on the samples before it. "into": [number of another sound, block] may stand beside
	          it (absent without): from some block on this sound is that one from its block on, to its end, so a driver may store these blocks once. Whoever
	          reads it holds it against the bytes
	seats     {name of a sound: byte}: where the song's maker has laid the sounds, counted from the lowest one, if some of them take turns in one place
	          there (absent without). A plan that a driver may use if it holds for its own loads
	tracks    eight lists of notes, channel A to H, each in the order of time. Notes of a channel never overlap

A note:

	at        tick of its start
	end       tick at which the key is let go, or null: it sounds until the next note of its channel cuts it (or until it is over by itself).
	          The last note may be held over the end of the song: then `end` lies behind the song's end, by as much as it reaches into the loop
	sound     number in `sounds`, or null for the chip's noise
	pitch     pitch register, 0 to 16383; for noise the clock of the noise generator, 0 to 31
	level     [left, right], 0 to 127 each
	envelope  [attack, decay, sustain level, sustain rate], or [gain byte]
	priority  1 to 15: 15 is the last to be lent to a sound effect
	echo      true if it goes into the echo unit
	tied      true if it goes on from the note before without a new start (absent if false)
	vibrato   [pitch steps per tick, ticks of a quarter wave, ticks before it begins] (absent without)
	sway      [steps, ticks of a quarter wave, ticks that it has already swayed when the note starts, volume, place]: moves between left and right (absent without).
	          `level` is then the middle: the left and right of that volume (0 to 255) at that place (0 left, 64 middle, 128 right)
	changes   [[tick, over, left, right], ...]: the level goes to left and right, at once (over = 0) or in a straight line over so many ticks
	fades     [[tick, gain byte], ...]: from here on the chip lets the note fade by itself with that gain, faster than its envelope (absent without)

Sound effects have a form of their own, for one voice.
"""
