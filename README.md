# fv1-patches

Spin FV-1 programs, flashed from a Mac to a 24LC32A EEPROM with a CH341A programmer. Any FV-1 pedal that loads its programs from a 24LC32A can use the image and the flashing steps.

The patches are written for the PedalPCB Arachnid v2. The Arachnid has three FV-1 controls, an analog dry/wet Mix knob, and a Mode switch that selects one of the EEPROM's eight 512-byte slots. Mode position 1 selects slot 0.

![The Flash tab of the Arachnid site, with eight patches in the Mode slots](docs/img/flash.png)

## Quick start

1. Do the [one-time setup](#one-time-setup-on-macos).
2. Run `make gui`. It opens the Arachnid site at http://localhost:8737.
3. Read the patches, and press Play on a card to hear one in the simulator.
4. Put eight patches in the Mode slots, put the EEPROM in the programmer, and press Flash chip. [Flashing](#flashing) has every step.

## Patches

[`docs/index.html`](docs/index.html) is the patch sheet: what each patch does, what every knob covers, three presets, and the sources for the numbers. [`docs/unused.html`](docs/unused.html) covers the patches that are not flashed. `make docs` writes both pages from the patches' own constants, so run it after changing a patch, a range or the Mode order.

![The patch sheet](docs/img/patch-sheet.png)

The Makefile's `PATCHES` line lists what is on the chip, in Mode order, and the patch sheet shows the same eight. Every other patch in `patches/` is kept, checked and shown on the shelf page, grouped by category.

Every patch uses the same controls, and clockwise always means more. Control 1 is Rate, how fast or how often: an LFO's speed, or the odds that a piece plays. Control 2 is Time, how long: a delay time, a loop length, or the length of each grain, fragment or slice. Control 3 is Amount, how much: depth, feedback or variation. On the tremolos, Time sets the shape of the wave. Most patches output only their wet signal, so Mix at noon is the classic blend and Mix fully wet is the effect alone. Glitch passes the dry signal itself and is meant for Mix fully wet. Each patch's Mix line on the patch sheet says which it is. Each patch's header comment lists its ranges, and each value is an `equ` at the top of the file.

All patches sit at Julia's wet level, which matched the dry level by ear on this Arachnid. Julia's `WET_GAIN` is +1 dB. To check a level, turn Amount to zero and switch Mix between fully dry and fully wet. Do not check it at Mix noon. There the wet and dry signals cancel at some frequencies, which sounds thinner whatever the levels are.

## Hardware

- A CH341A USB programmer, the common black board with a ZIF socket.
- The 24LC32A runs on 2.5 V to 5.5 V. The 5 V logic on the black CH341A board is safe for it.

## One-time setup on macOS

```sh
brew install libusb pipx
pipx install asfv1

git clone https://github.com/command-tab/ch341eeprom.git ~/.local/src/ch341eeprom
git -C ~/.local/src/ch341eeprom apply "$PWD/tools/ch341eeprom-macos.patch"
make -C ~/.local/src/ch341eeprom CFLAGS="-Wall -O2 -I$(brew --prefix)/include -L$(brew --prefix)/lib"
ln -sf ~/.local/src/ch341eeprom/ch341eeprom ~/.local/bin/ch341eeprom
```

Run these commands from this repo. `~/.local/bin` must be on `PATH`. Run `pipx ensurepath` if it is not. The `CFLAGS` are needed because clang does not search the Homebrew prefix on Apple Silicon.

`tools/ch341eeprom-macos.patch` fixes three bugs in `ch341eeprom` on macOS:

- macOS leaves the CH341A unconfigured. libusb then returns an error code when asked whether a kernel driver is attached. The tool took that error code as a yes, and it failed with `Couldnt configure USB device`.
- The tool set the USB configuration to the current one, which is none, instead of the default one.
- The CH341A ignored the tool's 10 ms wait between page writes. The EEPROM was then still busy and dropped every other 32-byte page. The tool now waits 15 ms on the Mac after each page.

## Flashing

1. Unplug the pedal's power. Pull the EEPROM out of its socket, and note which way the notch faces.
2. Put the chip in the CH341A's ZIF socket at the position the board marks for 24xx chips. Pin 1, at the notch, goes where the silkscreen puts pin 1.
3. Plug the CH341A into the Mac. Check that it shows up in programmer mode with product ID `0x5512`. Run `system_profiler SPUSBDataType | grep -B3 -A3 5512`. Product ID `0x5523` means the board is in serial mode, and its jumper is in the wrong position.
4. The first time you use a chip, save what is on it. Every later image is built on this file:

   ```sh
   ch341eeprom -v -s 24c32 -r banks/base.bin
   ```

5. Choose the eight patches and flash them:

   ```sh
   make gui
   ```

   This opens the Arachnid site at http://localhost:8737, with two tabs. Flash lists every patch by category. Drag a patch into one of the eight Mode slots, or pick a Mode in the patch's menu. Select a patch or a slot to read and rate it. On the chip shows the eight patches on the chip. Every patch card has a 1 to 5 star rating and a notes box. See [Ratings and notes](#ratings-and-notes).

   Flash builds `build/bank.bin` from `banks/base.bin` with each patch in its slot, writes the chip, verifies it, and reads it back. The new order then goes into the Makefile's `PATCHES` line, and the patch sheet in `docs/` is rewritten. The site refuses a chip that reads as one repeated byte, because that is a missing chip or a blank one. Stop it with Ctrl-C.

   Every patch card also has a Listen panel. See [Listening to a patch](#listening-to-a-patch).

   `make flash` does the same from the terminal with the order in the Makefile. It runs the full simulator check first, which takes over 20 minutes.
6. Put the chip back in the pedal with the notch facing the same way as before.

To restore the chip to how it was, run `ch341eeprom -s 24c32 -w banks/base.bin`.

## Ratings and notes

The site saves each card's stars and notes to `notes.json` in the repo folder. git ignores `notes.json`, because the repo is public and the notes are personal. Without a `notes.json`, the site starts with no notes and creates the file at the first save.

To keep the notes in a private place, such as a private backup repo, move the file there and link it back:

```sh
mv notes.json ~/private/fv1-notes.json
ln -s ~/private/fv1-notes.json notes.json
```

The site writes through the link, so the link stays in place.

## Listening to a patch

![A patch card with its rating, notes, Listen panel and knob ranges](docs/img/patch-card.png)

Each patch card on the site has a Listen panel. Pick a clip, load one of the card's presets or set Rate, Time, Amount and Mix, and press Play. The site runs the clip through `tools/fv1sim.py` and plays the result. The simulator renders about one second of audio per second, so an 8 s clip takes about 10 s. A Mix change on the same settings plays at once.

Two clips are built in: a Karplus-Strong guitar phrase and a saw-synth pad. Put your own clips, such as a DI guitar recording, in `samples/`. Any format `afconvert` reads works, and only the first 10 s play. Every clip is scaled to a peak of -15 dBFS, the level a guitar through a pedalboard peaks at in the Arachnid's FV-1. Dry and wet get the same playback gain.

From the terminal, `python3 tools/listen.py parting guitar 0.5 0.6 0.5 1` writes `build/listen.wav`. The knobs are Rate, Time, Amount and Mix, from 0 to 1.

The simulator does not match the chip for every pattern, so a patch that sounds right here can still fail on the pedal.

## Adding a patch

Write an `.asm` file in `patches/`. Give it an entry in `tools/guide.py` with one of the `GROUPS`, its knob rows and three presets. The patch sheet and the site read that entry. Add a check for the patch to `CHECKS` in `tools/fv1sim.py`, and run it with `python3 tools/fv1sim.py name`. `tools/fv1sim.py` runs the assembled machine code with the FV-1's fixed-point rules, because a wrong sign or scale on the FV-1 is only audible after a chip swap. Run `make check` for every patch, which takes over 20 minutes.

A patch that passes the simulator can still be silent on the chip. Bloom passed in four versions and was silent on the pedal in all four. `AGENTS.md` names the pattern that caused it.

## Changing the repo

`main` is protected. Every change goes through a pull request from a branch, and pull requests merge by squash only. Commits on `main` must be signed, and `main` cannot be force-pushed or deleted. A pull request needs no approval, but every review thread on it must be resolved before it merges. A merged branch is deleted on GitHub.

Run `make docs` before you commit a change to a patch or to `tools/guide.py`, so the patch sheet matches the patches.
