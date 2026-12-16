#!/usr/bin/env bash
# Cycle le rétroéclairage clavier : 0 -> 1 -> 2 -> 0
DEV='platform::kbd_backlight'
cur=$(brightnessctl -d "$DEV" get)
max=$(brightnessctl -d "$DEV" max)
brightnessctl -q -d "$DEV" set $(( (cur + 1) % (max + 1) ))
