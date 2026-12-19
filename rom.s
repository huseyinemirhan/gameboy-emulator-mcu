.section .rodata

.global rom
rom:
    .incbin "../game_rom.gb"  ;Change with your own rom file
.global rom_end
rom_end:

.global boot_rom_data
boot_rom_data:
    .incbin "../boot_rom.gb"
