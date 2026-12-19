# Game Boy Emulator on Raspberry Pi Pico 2

A Nintendo Game Boy (DMG) emulator implemented in C for the Raspberry Pi Pico 2 (RP2350).

The project started as an attempt to run a Game Boy emulator on the STM32F103 Blue Pill. After running into the memory constraints of the STM32F103, development moved to the Raspberry Pi Pico 2, where the additional RAM and dual-core architecture made a more complete implementation possible.

The current implementation runs on a Pico 2, renders the Game Boy display on an ILI9341 TFT, and accepts input from a physical joystick and buttons.

## Overview

The emulator implements the main components required to run original Game Boy software:

- LR35902 CPU instruction execution
- Game Boy memory map and cartridge handling
- MBC1 ROM banking
- Cycle-based PPU execution
- Timer and interrupt handling
- Input handling
- DMG boot ROM execution
- Dual-core display pipeline
- ILI9341 TFT output using SPI and DMA

The project is still under development. Compatibility is currently limited, and some hardware and emulation features remain incomplete.

## Hardware

The current prototype consists of:

| Component | Hardware |
|---|---|
| Microcontroller | Raspberry Pi Pico 2 (RP2350) |
| Display | ILI9341 TFT, 320 × 240 |
| Display interface | SPI |
| Input | Analog joystick and four physical buttons |

There is no external storage module. The Game Boy ROM and boot ROM are embedded directly into the firmware during compilation.

### Display connections

The current ILI9341 driver uses SPI0.

| ILI9341 Signal | Pico 2 GPIO |
|---|---:|
| SCK | GP18 |
| MOSI | GP19 |
| MISO | GP16 |
| CS | GP17 |
| DC | GP20 |
| RST | GP21 |

### Input connections

| Input | Pico 2 GPIO |
|---|---:|
| A | GP2 |
| B | GP3 |
| Start | GP4 |
| Select (joystick switch) | GP6 |
| Joystick X | GP26 (ADC0) |
| Joystick Y | GP27 (ADC1) |

The GPIO buttons use internal pull-up resistors. The joystick's analog outputs are read through the Pico's ADC.

**Note:** These pin assignments reflect the current source configuration. Check the definitions in `inputs.c` and `ili9341.h` before wiring a different display or controller.

## Architecture

The emulator is divided into two main parts: the Game Boy emulation core and the Pico-specific hardware implementation.

### CPU

The CPU module implements the Sharp LR35902 processor used in the original Game Boy.

The CPU advances by executing individual instructions and returning their corresponding cycle counts. These cycle counts are passed to the PPU and timer implementations to maintain synchronization between the emulated hardware components.

### Memory and cartridge

The memory subsystem implements the Game Boy memory map.

Cartridge initialization reads the ROM header to determine cartridge information, including cartridge type and external RAM size.

MBC1 banking logic is implemented, including ROM bank selection, RAM enable handling and banking mode selection.

External cartridge RAM is not currently functional. Although the cartridge header is parsed and RAM banking logic exists, the RAM allocation is disabled.

### PPU

The Pixel Processing Unit handles Game Boy graphics emulation.

The original Game Boy has a resolution of 160 × 144 pixels. The PPU implementation advances according to CPU cycle counts and handles the main LCD operating modes:

- OAM Search
- Pixel Transfer
- H-Blank
- V-Blank

The PPU generates the Game Boy frame data, which is subsequently passed to the display subsystem.

### Dual-core display pipeline

One of the main reasons for moving to the RP2350 was the availability of two CPU cores.

The implementation separates emulation and display processing:

**Core 0 — Emulation**

- CPU instruction execution
- Memory operations
- Cartridge handling
- PPU execution
- Timer and interrupt handling
- Input polling

**Core 1 — Display**

- Frame buffer processing
- Pixel scaling
- RGB565 conversion
- TFT updates through SPI DMA

Two intermediate frame buffers are used to transfer frame data between the emulation and display subsystems. A separate display buffer is used for the scaled output.

The display core does not block the emulation core while transferring frames. If the display is still processing a previous frame, a new frame can be dropped rather than stalling CPU execution.

This allows the emulation and display transfer workloads to operate independently.

### Display driver

The display is driven by an ILI9341 controller using SPI0 and DMA.

The Game Boy's 160 × 144 output is scaled to the TFT's 320 × 240 resolution.

The display pipeline uses RGB565 color output and DMA transfers to reduce CPU overhead during screen updates.

### Input handling

The input module translates physical controller inputs into the Game Boy joypad register format.

Directional input is obtained through an analog joystick, while A, B, Start and Select are handled through GPIO inputs.

### Agent link and diagnostics

The project also includes an `agent_link` module for communication with the emulator over USB serial.

It provides an additional interface for interacting with and inspecting the running emulator, separate from the physical controller.

The project also includes optional profiling counters for monitoring emulation frames, display frames, dropped frames and rendering timings.

## Project Structure

```text
gameboy-emulator-mcu/
│
├── src/
│   ├── cpu/
│   │   ├── cpu.c
│   │   └── cpu.h
│   │
│   ├── memory/
│   │   ├── cartridge.c
│   │   ├── cartridge.h
│   │   ├── memory.c
│   │   └── memory.h
│   │
│   ├── ppu/
│   │   ├── ppu.c
│   │   └── ppu.h
│   │
│   ├── platform/
│   │   └── pico/
│   │       ├── agent_link.c
│   │       ├── agent_link.h
│   │       ├── ili9341.c
│   │       ├── ili9341.h
│   │       ├── inputs.c
│   │       ├── inputs.h
│   │       ├── tft_screen.c
│   │       └── tft_screen.h
│   │
│   └── main.c
│
├── rom.s
├── game_rom.gb          # User-provided Game Boy ROM
├── boot_rom.gb          # User-provided DMG boot ROM
├── CMakeLists.txt
├── README.md
└── .gitignore
```

## Building

### Requirements

- Raspberry Pi Pico 2
- Raspberry Pi Pico SDK (2.2.0)
- CMake 3.20 or newer
- ARM GNU Toolchain
- Ninja or another supported CMake generator

The project uses CMake and the Raspberry Pi Pico SDK. The target board is configured as `pico2`.

### 1. Clone the repository

```bash
git clone https://github.com/huseyinemirhan/gameboy-emulator-mcu.git
cd gameboy-emulator-mcu
```

### 2. Prepare the ROM files

The project requires two binary files:

- `game_rom.gb`: A Game Boy game ROM.
- `boot_rom.gb`: The original DMG boot ROM.

Place both files in the project root, alongside `CMakeLists.txt`.

The files are embedded into the firmware through `rom.s`, which uses the GNU assembler `.incbin` directive.

The current assembly source references:

```asm
.section .rodata

.global rom
rom:
    .incbin "../game_rom.gb"

.global rom_end
rom_end:

.global boot_rom_data
boot_rom_data:
    .incbin "../boot_rom.gb"
```

If you want to use a different game, simply replace `game_rom.gb` with your chosen ROM while keeping the filename unchanged.

The boot ROM is required because the current initialization explicitly enables it before starting CPU execution.

### 3. Configure the Pico SDK

Install the Raspberry Pi Pico SDK and its toolchain.

The current `CMakeLists.txt` includes `pico_sdk_import.cmake`. Make sure this helper is available in the project root before configuring the build. It can be obtained from the Pico SDK's `external` directory.

Set `PICO_SDK_PATH` to your local SDK installation.

### 4. Configure and build

```bash
cmake -S . -B build -DPICO_BOARD=pico2 -DPICO_SDK_PATH=/path/to/pico-sdk
cmake --build build -j
```

On Windows, replace the SDK path with the appropriate Windows path.

The resulting UF2 firmware should be generated as:

```text
build/gb_emulator_pico.uf2
```

The board will reboot and start the emulator.

## Current Compatibility

The following games have been tested on the physical prototype:

| Game | Result |
|---|---|
| Tetris | Boots and runs |
| Dr. Mario | Boots and runs |
| Kirby | Boots and runs |
| Super Mario Land | Boots and runs |

### Known limitations

- External cartridge RAM is not implemented.
- MBC1 support is incomplete for cartridges requiring external RAM.
- MBC3 and MBC5 are not currently implemented as functional banking controllers.
- Audio emulation is not implemented.
- The TFT occasionally displays a white screen. This may be related to the prototype's jumper-wire connections or signal integrity and has not yet been conclusively diagnosed.
- Save data and persistent cartridge RAM are not supported.

## Development Notes

### Windows-version:
After finishing up the main functionalities of the emulator I tested the whole emulator on my PC using the CMD as a screen. I ran into some problems with the way I displaed the frames in the CMD however those issues proved to be not too hard to fix


### The initial attempt with STM32F103

This project was first designed to work on a blue pill F103 board; however, while the bare CPU emulation worked fine and I even managed to squeeze the game screen inside the flash, loading the ROM file proved to be nearly impossible. Even after I managed to make the code compile, I kept on running to stack problems. So I decided to screw the whole Blue Pill idea for the time being.

### Moving to the Raspberry Pi Pico 2

Development then moved to the Raspberry Pi Pico 2. The RP2350 provides substantially more SRAM and processing power, allowing the emulator to use a more complete memory layout and a separate display-processing core. The port also made it possible to use the Pico SDK's SPI, DMA, ADC and multicore functionality.

### Getting games running

After porting the CPU and memory subsystems, MBC1 banking support and PPU execution were developed further. 

Several games were successfully booted and tested on the hardware, demonstrating that the emulator could run actual Game Boy software rather than only isolated CPU or graphics tests.
The project then evolved into a standalone hardware prototype with an ILI9341 display and physical controls.

## Roadmap

- [ ] Implement external cartridge RAM allocation and access.
- [ ] Improve MBC1 compatibility.
- [ ] Investigate Link's Awakening boot failure.
- [ ] Improve PPU accuracy and timing.
- [ ] Investigate intermittent TFT white-screen issues.
- [ ] Implement additional Memory Bank Controllers.
- [ ] Improve overall game compatibility.
- [ ] Add audio emulation.
- [ ] Improve the physical enclosure and wiring.

## References

- [Pan Docs – Game Boy Technical Reference](https://gbdev.io/pandocs/)
- [Game Boy: Complete Technical Reference](https://gekkio.fi/files/gb-docs/gbctr.pdf)
- [Game Boy Development Wiki](https://gbdev.io/)

## Author

**Hüseyin Emirhan**

- GitHub: [@huseyinemirhan](https://github.com/huseyinemirhan)
