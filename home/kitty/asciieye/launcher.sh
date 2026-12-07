#!/usr/bin/env bash

splash=$1
fish=$2
shift 2

# kitty increments this ID for new panes/tabs. Only splash on the first pane
# of a regular kitty process, never when running an explicit shell command.
if [[ $# == 0 && -t 0 && -t 1 && ${KITTY_WINDOW_ID:-} == 1 ]]; then
    "$splash" "${KITTY_ASCIIEYE_THEME:-violet}" "${KITTY_ASCIIEYE_SCALE:-0.8}" || true
fi
exec "$fish" "$@"
