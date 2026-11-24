#!/usr/bin/env bash
EFFECT_TYPE="gradient_flow"
export EFFECT_TYPE
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../scripts/RainbowBorders.sh" "$@"
