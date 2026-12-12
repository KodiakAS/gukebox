#!/usr/bin/env bash

# shellcheck disable=SC1091
GUKEBOX_HOME="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || return 1

source "${GUKEBOX_HOME}/libs/common.sh" || return 1
source "${GUKEBOX_HOME}/libs/logging.sh" || return 1
source "${GUKEBOX_HOME}/libs/util.sh" || return 1
source "${GUKEBOX_HOME}/libs/parallel.sh" || return 1
source "${GUKEBOX_HOME}/libs/git.sh" || return 1

# Opt in explicitly so importing the library preserves the caller's traps and options.
function gb::enable_strict_mode() {
    set -euo pipefail
    gb::log::enable_error_handler
}
