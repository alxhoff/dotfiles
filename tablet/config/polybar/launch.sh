#!/bin/sh
# Restart the tablet's single polybar bar. Called from the i3 config.

pkill -x polybar
while pgrep -x polybar >/dev/null; do sleep 0.2; done

polybar tablet >/tmp/polybar-tablet.log 2>&1 &
