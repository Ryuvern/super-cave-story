# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Builds the PC helpers of the music converter into build/music/native.
OUT := ../../build/music/native

# fast.so, brrl.so and shut.so are what the songs are made with. Their options say: exactly the same sums on every machine, so that everybody gets the same bytes. Several programs may ask for one at the same time, so each is written under another name first: nobody loads half a file.
all: $(OUT)/fast.so $(OUT)/brrl.so $(OUT)/shut.so

$(OUT)/fast.so: fast.c Makefile
	mkdir -p $(OUT)
	gcc -O3 -ffp-contract=off -shared -fPIC -o $@.$$$$ $< -lm && mv $@.$$$$ $@

# The encoder for the inside of loops (music/loops.py).
$(OUT)/brrl.so: brrl.cpp Makefile
	mkdir -p $(OUT)
	g++ -O3 -ffp-contract=off -shared -fPIC -o $@.$$$$ $< && mv $@.$$$$ $@

# The encoder for rounds that end exactly where they began (music/faithful/shut.py).
$(OUT)/shut.so: shut.cpp Makefile
	mkdir -p $(OUT)
	g++ -O3 -ffp-contract=off -shared -fPIC -o $@.$$$$ $< && mv $@.$$$$ $@

.PHONY: all
