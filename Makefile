# The Arachnid reads eight programs from one 4 KB EEPROM, so a flash rewrites
# every slot. Mode position N runs the Nth patch in PATCHES. The image starts
# from banks/base.bin, the chip as it was before these patches, so a slot
# with no patch keeps its old program. Patches in patches/ that are not in
# PATCHES are kept and checked, but not flashed.

PATCHES = parting chanceloop shards cloud octavecloud undertow tempofreeze freezeshards

BANK = build/bank.bin

$(BANK): Makefile banks/base.bin $(PATCHES:%=patches/%.asm)
	mkdir -p build
	cp banks/base.bin $@
	slot=0; for p in $(PATCHES); do asfv1 -q -b -p $$slot patches/$$p.asm $@ || exit 1; slot=$$((slot + 1)); done

check:
	python3 tools/fv1sim.py

docs:
	python3 tools/guide.py

gui:
	python3 tools/flasher.py

flash: check $(BANK)
	ch341eeprom -s 24c32 -w $(BANK)
	ch341eeprom -s 24c32 -V $(BANK)

.PHONY: check docs flash gui
