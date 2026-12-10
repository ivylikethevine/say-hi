#!/bin/sh
# What `nano` is aliased to in a session (a line of the overlay's wiring.sh),
# and so what $EDITOR names where nano is the editor: nano.sh <n> <words...>,
# the first <n> words hi's own, the flag and the nanorc that rode.
#
# It runs the first nano on $PATH that is nano, on every word. One that is a
# link to pico is passed over: macOS's /usr/bin/nano is, and pico takes the
# flag's path as the file to edit. With no other, the nano there is gets the
# words after hi's alone. Chosen at each run, by the $PATH of whoever asks,
# so a shell's start pays nothing for it. POSIX sh. GLOSSARY: HI.62
_hi_n="$1"
shift
_hi_p="$PATH:"
while [ -n "$_hi_p" ]; do
  _hi_f="${_hi_p%%:*}"
  _hi_f="${_hi_f:-.}/nano"
  _hi_p="${_hi_p#*:}"
  [ -f "$_hi_f" ] && [ -x "$_hi_f" ] || continue
  if [ -L "$_hi_f" ]; then
    case "$(readlink "$_hi_f" 2>/dev/null)" in pico | */pico) continue ;; esac
  fi
  # shellcheck disable=SC2093 # the walk ends at the first nano that is nano
  exec "$_hi_f" "$@"
done
shift "$_hi_n"
exec nano "$@"
