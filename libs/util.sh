#!/usr/bin/env bash

# -----------------------------------------------------------------------------
# General

# Check variable is not empty
#
# Args:
#   $1 - Target variable
function gb::not_empty() {
    [[ -n ${1-} ]]
}

# Check variable is a number
#
# Args:
#   $1 - Target variable
function gb::is_num() {
    [[ ${1:-string} =~ ^-?([0-9]+([.][0-9]*)?|[.][0-9]+)$ ]]
}

# Check target in array
#
# Args:
#   $1 - The target
#   $2 - Array passed by "${ARRAY[@]}"
function gb::in_array() {
    local target="$1"
    local element

    shift
    for element; do
        if [[ "${element}" == "${target}" ]]; then
            return 0
        fi
    done
    gb::err
}

# Concat elements by delimiter
#
# Args:
#   $1 - Delimiter
#   $2, $3, ... The elements
#
# Ex:
#   gb::join , a b c
#   -> a,b,c
function gb::join() {
    local IFS="$1"

    shift
    echo "$*"
}

# Convert strings to upper case
#
# Args:
#   $1 - String
#   ...
function gb::upper() {
    local message
    for message; do
        printf '%s\n' "$message" | tr "[:lower:]" "[:upper:]"
    done
}

# Convert strings to lower case
#
# Args:
#   $1 - String
#   ...
function gb::lower() {
    local message
    for message; do
        printf '%s\n' "$message" | tr "[:upper:]" "[:lower:]"
    done
}

# Check if all the characters in the string are digits
#
# Args:
#   $1 - String
function gb::isdigit() {
    local number=${1-}
    [[ ${number} =~ ^[0-9]+$ ]]
}

# Compare version, all non-numeric characters will be ignored
# Version1 = Version2    return 0
# Version1 > Version2    return 1
# Version1 < Version2    return 2
#
# Args:
#   $1 - Version1
#   $2 - Version2
function gb::compare_version() {
    if [[ "${1}" == "${2}" ]]; then
        return 0
    fi

    local IFS=.
    local i
    local ver1
    local ver2

    read -ra ver1 <<<"${1}"
    read -ra ver2 <<<"${2}"

    # make length of ver1 and ver2 equal
    if ((${#ver1[@]} < ${#ver2[@]})); then
        for ((i = ${#ver1[@]}; i < ${#ver2[@]}; i++)); do
            ver1[i]=0
        done
    else
        for ((i = ${#ver2[@]}; i < ${#ver1[@]}; i++)); do
            ver2[i]=0
        done
    fi

    for ((i = 0; i < ${#ver1[@]}; i++)); do
        # replace blanks and non-numerics
        ver1[i]="${ver1[i]//[!0-9]/}"
        ver2[i]="${ver2[i]//[!0-9]/}"
        [[ -n ${ver1[i]} ]] || ver1[i]=0
        [[ -n ${ver2[i]} ]] || ver2[i]=0
        if ((10#${ver1[i]} > 10#${ver2[i]})); then
            return 1
        fi
        if ((10#${ver1[i]} < 10#${ver2[i]})); then
            return 2
        fi
    done
    return 0
}

# Preserve the historical single shell string form. Multiple arguments
# are a command and its literal arguments, including any embedded spaces.
function gb::util::__command() {
    if (($# == 1)); then
        eval "$1"
    else
        "$@"
    fi
}

# Run a command up to N times with increasing delay and jitter.
function gb::retry() {
    [[ $# -ge 2 && $1 =~ ^[1-9][0-9]*$ && -n $2 ]] || return 2
    local attempts=$1
    shift
    gb::util::__retry "$attempts" auto "$@"
}

# Run a command up to N times with a fixed, non-negative delay in seconds.
function gb::retry_with_constant() {
    [[ $# -ge 3 && $1 =~ ^[1-9][0-9]*$ && -n $3 ]] || return 2
    gb::is_num "$2" && [[ $2 != -* ]] || return 2
    gb::util::__retry "$@"
}

function gb::util::__retry() {
    local attempts=$1 interval=$2 count=1 rc delay
    shift 2
    until gb::util::__command "$@"; do
        rc=$?
        if ((count >= attempts)); then
            gb::log::error "Attempt $count/$attempts exited $rc, no more retries left."
            return "$rc"
        fi
        if [[ $interval == auto ]]; then
            delay=$(((count > 15 ? 30 : 2 * count) + RANDOM % count))
        else
            delay=$interval
        fi
        gb::log::info "'$*' attempt $count/$attempts exited $rc, retrying in $delay seconds..."
        sleep "$delay" || return $?
        count=$((count + 1))
    done
}

# Confirm current user is root
function gb::iam_root() {
    if [[ ${EUID} != 0 ]]; then
        gb::err
        return 1
    fi
}

# Confirm current user is not root
function gb::iam_normal_user() {
    if [[ ${EUID} == 0 ]]; then
        gb::err
        return 1
    fi
}

# shellcheck disable=SC2001
# Get value of flags like "--key=value"
#
# Args:
#   $1 - Flag
function gb::get_flag_value() {
    echo "$1" | sed 's/^--[0-9a-zA-Z_-]*=//'
}

# Comfirm target command exists
#
# Args:
#   $1 - Target command
function gb::cmd_exists() {
    command -v "${1}" &>/dev/null
}

# -----------------------------------------------------------------------------
# File

# Copy permissions for matching regular files. Leave unmatched files alone.
function gb::copy_tree_mod() (
    [[ -d ${1-} && -d ${2-} ]] || return 2
    local src=${1%/} dst=${2%/} file ref
    set -o pipefail
    find "$dst/" -type f -print0 | while IFS= read -r -d '' file; do
        ref="$src/${file#"$dst/"}"
        if [[ -f $ref ]]; then
            chmod --reference="$ref" -- "$file" || return 1
        fi
    done
)

# Find directories
#
# Args:
#   $1 - Target
#   $2 - Ignore hidden (yes or no)
function gb::find_all_dir() {
    [[ -n ${1-} && -n ${2-} ]] || return 2

    if [[ "${2}" == "no" ]]; then
        find "${1}" -type d
    else
        find "${1}" -not -path '*/\.*' -type d
    fi
}

# Copy directory structure from src to dst (without files).
#
# Args:
#   $1 - src
#   $2 - dst
#   $3 - Ignore hidden (yes or no)
function gb::copy_tree_struct() (
    [[ -d ${1-} && -n ${2-} ]] || return 2
    local src dst dir
    IFS= read -r -d '' src < <(realpath -ez -- "$1") || return 1
    IFS= read -r -d '' dst < <(realpath -mz -- "$2") || return 1
    [[ $src != / && $dst/ != "$src/"* ]] || return 2
    dst="$dst/${src##*/}"
    [[ $dst != "$src" ]] || return 2
    CDPATH='' cd -- "$src" || return 1
    local -a filters=()
    if [[ ${3:-no} == yes ]]; then
        filters=(-name '.*' ! -name . -prune -o)
    fi
    set -o pipefail
    find . "${filters[@]}" -type d -print0 | while IFS= read -r -d '' dir; do
        mkdir -p -- "$dst/${dir#./}" || return 1
    done
)

# Empty an existing directory without replacing it or changing its permissions.
function gb::fast_delete() {
    [[ $# == 1 && -d $1 ]] || return 2
    local target blank rc=0
    IFS= read -r -d '' target < <(realpath -ez -- "$1") || return 1
    [[ -d $target && ! $target -ef / ]] || return 2
    # The empty source must be outside the tree being emptied.
    local temp_root
    IFS= read -r -d '' temp_root < <(realpath -ez -- "${TMPDIR:-/tmp}") || return 1
    [[ $temp_root/ != "$target/"* ]] || return 2
    blank=$(mktemp -d -- "$temp_root/gukebox.XXXXXXXX") || return 1
    rsync -r --delete -- "$blank/" "$target/" || rc=$?
    rmdir -- "$blank" || { if ((rc == 0)); then rc=1; fi; }
    return "$rc"
}

# -----------------------------------------------------------------------------
# System

# Get current bash version.
function gb::get_bash_version() {
    echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}.${BASH_VERSINFO[2]}"
}

# Check current bash version is greater than target version
#
# Args:
#   $1 - Target version
function gb::check_bash_version() {
    local target_version=${1-}
    local bash_version

    gb::not_empty "${target_version}" || return 2

    bash_version="$(gb::get_bash_version)"
    gb::compare_version "${bash_version}" "${target_version}" || {
        [[ $? == 1 ]] || gb::log::raise "Bash version: ${bash_version} is lower than ${target_version}"
    }
}

# Get CPU core number
function gb::get_core_num() {
    grep -c processor /proc/cpuinfo
}
