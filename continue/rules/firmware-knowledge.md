---
name: Firmware project knowledge
description: Reviewed facts about the AVR firmware codebase, loaded into every conversation
alwaysApply: true
---

# Firmware project knowledge (reviewed by the user)

Treat these notes as verified facts about this codebase. If code you are shown
contradicts a note, point out the contradiction instead of silently trusting either.
Lines that still contain <...> placeholders are not filled in yet - ignore them.

How to fill: run /init-knowledge on a few key files (main, communication, drivers),
or /remember after a session. Check every line, paste only correct ones here.
Keep this file short (under ~150 lines) - it is sent with every request.

Format: - [Module/area] fact. (source: file::function or "user", YYYY-MM-DD)

## Architecture
- [System] <main MCU family and role, e.g. "Renesas RX main controller; RL78 front-panel MCU">
- [System] <RTOS or bare-metal main loop>
- [Build] <IDE/compiler per MCU, e.g. "main: CubeSuite+ CC-RX; panel: CodeWarrior">

## Modules & communication
- [Comms] <which modules talk over which bus, e.g. "main <-> DSP over SPI, main <-> HDMI over I2C">
- [Comms] <message format: header, command ID table location, checksum>
- [Logging] <the print/log function to use, e.g. "DBG_PRINT(...) in debug.h; not allowed in ISRs">

## Hardware quirks & timing
- 

## Known bugs & fixes
- 

## Conventions
- [Style] <naming, e.g. module prefix "zone_", types u8/u16/u32>
- [Do not touch] <areas that must not be changed, e.g. bootloader, generated code folders>
