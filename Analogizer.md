# Genesis with the Analogizer

**English** · [Español](Analogizer.es.md)

Set everything in [Analogizer Toolbox](https://github.com/RndMnkIII/AnalogizerToolbox), 1.1.0 or later for the options marked new. It writes
`Assets/analogizer/common/analogizer.bin`, which this core reads as it starts.

## 480 lines (new)

*SETUP → Lines on TV*, for RGBS, RGsB and YPbPr. **NATIVE** is the game's own picture, as before.

| Setting | Out of the adapter |
| --- | --- |
| 480i | 15.73 kHz, 59.92 Hz |
| 480p | 31.46 kHz, 59.92 Hz |
| 576i (50 Hz games) | 15.53 kHz, 49.70 Hz |
| 576p (50 Hz games) | 31.06 kHz, 49.70 Hz |

- The game and its clock are not changed: the output follows the game's frame.
- It runs a line or so behind the game; there is no frame buffer.
- 480p and 576p are 31 kHz and can damage a CRT that only does 15 kHz.
- 480i or 576i is chosen by the speed the game runs at: 50 Hz games come out as 576i or 576p.
- Games with an interlaced mode of their own (Sonic 2's two players) send it as it is with 480i.
- Virtua Racing (the SVP bitstream) has no room for it and always sends its native picture.

## PlayStation and N64 pads (new)

| | PlayStation | N64 |
| --- | --- | --- |
| D-pad | D-pad, left stick* | D-pad, stick |
| A | □ | A |
| B | ✕ | C ↓ |
| C | ○ | C → |
| X | L1 | B |
| Y | △ | C ← |
| Z | R1 | C ↑ |
| Mode | Select | Z |
| Start | Start | Start |

\* With *PlayStation analog*.

- N64: up to four pads, players 3 and 4 with the assignment *Ports 1-4 to P1-P4*. PlayStation: two pads, with the adapter's A/B switch on B.
- The PlayStation reader (`src/fpga/analogizer/anz_psx.sv`) is new, written for this under the GPL.

## What has been checked

In simulation: every dot of each of these modes against the game's, the sync's widths and rates, and both kinds
of pad on the cartridge's pins. GitHub Actions compiles the core and refuses a bitstream that misses timing.
**Nothing here has been tried on a Pocket, a TV or with real pads yet.**
