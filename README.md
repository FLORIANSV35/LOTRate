# LOTRate

**Lua Of the Rates**

*One Lua to rule them all*

A Lua script for EdgeTX: enter your rates on the radio, then overwrite the ones on your drone.
For Betaflight with an ELRS or Crossfire link.

## Features

- 3 profiles stored on the radio, with custom names (8 characters max)
- All 5 rate types: ACTUAL, BETAFLIGHT, RACEFLIGHT, KISS, QUICK
- Roll, pitch and yaw (throttle, PIDs and filters are left untouched)
- Sends, saves, then reads back to check
- Radio / drone comparison with `READ DRONE`

## Installation

Copy `LOTRate.lua` to `/SCRIPTS/TOOLS/` on the radio's SD card.

## Usage

1. Power up the drone, disarmed, and wait for the link.
2. On the radio: SYS → Tools → **LOTRate**.
3. Pick a profile, adjust the values if needed, then `SEND` and confirm.

Sending overwrites the drone's **active rate profile**. The initial values are defaults:
enter your own before sending. Changing the rate type does not convert the values.

## Warning

Tested in real conditions. To be safe, do your first try with the **props off**,
then check in Betaflight Configurator.

## License

[MIT](LICENSE)
