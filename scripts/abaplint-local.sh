#!/bin/sh
# usage: scripts/abaplint-local.sh [<abaplint checkout>] | --restore   see abaplint-local.mjs
exec node "$(dirname "$0")/abaplint-local.mjs" "$@"
