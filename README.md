# fv1-patches

Spin FV-1 programs, flashed from a Mac to a 24LC32A EEPROM with a CH341A programmer. Any FV-1 pedal that loads its programs from a 24LC32A can use the image and the flashing steps.

The patches are written for the PedalPCB Arachnid v2. The Arachnid has three FV-1 controls, an analog dry/wet Mix knob, and a Mode switch that selects one of the EEPROM's eight 512-byte slots. Mode position 1 selects slot 0.

## Patches

[`docs/index.html`](docs/index.html) is the patch sheet: what each patch does, what every knob covers, three presets, and the sources for the numbers. [`docs/unused.html`](docs/unused.html) covers the patches that are not flashed. `make docs` writes both pages from the patches' own constants, so run it after changing a patch, a range or the Mode order.

| Mode | Patch | Modelled on |
|------|-------|-------------|
| 1 | [Julia](patches/julia.asm) | Walrus Audio Julia |
| 2 | [Ensemble](patches/ensemble.asm) | Dytronics Tri-Stereo Chorus |
| 3 | [Warble](patches/warble.asm) | Fairfield Circuitry Shallow Water |
| 4 | [Tape](patches/tape.asm) | Strymon Deco lag deck |
| 5 | [Reverse](patches/reverse.asm) | reverse delay |
| 6 | [Haze](patches/haze.asm) | Hologram Microcosm Haze, Chase Bliss Mood Slip |
| 7 | [Mosaic](patches/mosaic.asm) | Hologram Microcosm Mosaic |
| 8 | [Glitch](patches/glitch.asm) | OBNE Parting, Hologram Microcosm Interrupt |

Not in use, kept and checked: [Phaser](patches/phaser.asm) (MXR Phase 90), [Vibe](patches/vibe.asm) (Shin-ei Uni-Vibe), [Flanger](patches/flanger.asm) (EHX Electric Mistress) and [Tremolo](patches/tremolo.asm) (Fender harmonic tremolo). The Makefile's `PATCHES` list decides what is flashed, in Mode order.

Every patch uses the same controls. Control 1 is Rate, Control 2 is Depth, and Control 3 is Lag, which is always a time. Seven patches output only their wet signal, so Mix at noon is the classic blend and Mix fully wet is the effect alone. Glitch passes the dry signal itself and is meant for Mix fully wet. Each patch's header comment lists its ranges, and each value is an `equ` at the top of the file.

All patches sit at Julia's wet level, which matched the dry level by ear on this Arachnid. Julia's `WET_GAIN` is +1 dB. To check a level, turn Depth to zero and switch Mix between fully dry and fully wet. Do not check it at Mix noon. There the wet and dry signals cancel at some frequencies, which sounds thinner whatever the levels are.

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

5. Build, flash and verify:

   ```sh
   make flash
   ```

   `make flash` first runs the simulator check. It then builds `build/bank.bin` from `banks/base.bin` with each patch in its slot. It writes the image to the chip and reads the chip back to verify the write.
6. Put the chip back in the pedal with the notch facing the same way as before.

To restore the chip to how it was, run `ch341eeprom -s 24c32 -w banks/base.bin`.

## Adding a patch

Write an `.asm` file in `patches/` and add its name to `PATCHES` in the `Makefile`. Its place in the list is its Mode position. Then run `make check`. `tools/fv1sim.py` runs the assembled machine code with the FV-1's fixed-point rules, because a wrong sign or scale on the FV-1 is only audible after a chip swap. The checks for a new patch go in that file.
