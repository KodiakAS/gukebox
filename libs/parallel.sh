#!/usr/bin/env bash

function gb::get_self_fd() {
    ls "/proc/$BASHPID/fd"
}

# Create a private, unlinked FIFO. The caller closes GB_FREE_FD after use.
function gb::mkpipe() {
    gb::check_bash_version "4.1.0" || return 1
    local dir
    dir=$(mktemp -d) || return 1
    # shellcheck disable=SC2034 # Public output descriptor.
    if ! mkfifo "$dir/pipe" || ! exec {GB_FREE_FD}<>"$dir/pipe"; then
        rm -rf -- "$dir"
        return 1
    fi
    rm -rf -- "$dir"
}

# Run in a subshell so wait -n can only consume this pool's jobs.
# slots maps each outstanding PID to its worker number.
function gb::parallel::__pool() (
    local limit=$1 mode=$2 duration=$3
    shift 3
    local -A slots=()
    local slot=0 active=0 status=0 rc pid job start now
    local can_wait_any=0
    if ((BASH_VERSINFO[0] > 5 || (BASH_VERSINFO[0] == 5 && BASH_VERSINFO[1] >= 1))); then
        can_wait_any=1
    fi

    if [[ $mode == timed && $duration != 0 ]]; then
        start=$(date +%s%N) || return 1
    fi

    while true; do
        if [[ $mode == file ]]; then
            IFS= read -r job || [[ -n $job ]] || break
            [[ $job =~ [^[:space:]] ]] || continue
        fi

        if ((active == limit)); then
            rc=0
            unset pid
            if ((can_wait_any)); then
                wait -n -p pid || rc=$?
            fi
            # Older Bash, or all children already finished before wait -n.
            if [[ -z ${pid:-} ]]; then
                for pid in "${!slots[@]}"; do break; done
                rc=0
                wait "$pid" || rc=$?
            fi
            slot=${slots[$pid]}
            unset 'slots[$pid]'
            active=$((active - 1))
            if ((rc != 0 && status == 0)); then
                status=$rc
            fi
        fi

        # Check after waiting for capacity. Never start a replacement at expiry.
        if [[ $mode == timed ]]; then
            if ((duration > 0)); then
                now=$(date +%s%N) || {
                    status=1
                    break
                }
                if (((now - start) / 1000000000 >= duration)); then break; fi
            fi
            gb::log::info "[worker-$slot] START: $*"
            (gb::util::__command "$@") </dev/null &
        else
            gb::log::info "[worker-$slot] START: $job"
            (eval "$job") </dev/null &
        fi
        slots[$!]=$slot
        active=$((active + 1))
        slot=$active
    done

    for pid in "${!slots[@]}"; do
        wait "$pid" || {
            rc=$?
            if ((status == 0)); then status=$rc; fi
        }
    done
    return "$status"
)

# Arguments: concurrency, duration in whole seconds (0 = forever), command.
function gb::run_command_parallel() {
    [[ $# -ge 3 && $1 =~ ^[1-9][0-9]*$ && $2 =~ ^(0|[1-9][0-9]*)$ && -n $3 ]] || return 2
    local limit=$1 duration=$2
    shift 2
    gb::parallel::__pool "$limit" timed "$duration" "$@"
}

# Arguments: concurrency, path to a file of trusted shell commands.
function gb::run_command_file_parallel() {
    [[ $# == 2 && $1 =~ ^[1-9][0-9]*$ && -f $2 && -r $2 ]] || return 2
    gb::parallel::__pool "$1" file 0 <"$2"
}
