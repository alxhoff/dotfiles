#!/usr/bin/env bash
# Stock Steam Link + --windowed (avoids mouse capture traps on Wayland).
exec /usr/bin/steamlink --windowed "$@"
