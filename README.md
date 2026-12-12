# gukebox

Bash helpers for logging, retries, parallel jobs, file operations and Git.
The project is in development. CI covers Bash 5.1 and 5.2 on Linux with GNU
coreutils and findutils. Install rsync for `gb::fast_delete` and Git for
the repository helpers.

## Import

```bash
source "${PATH_TO_GUKEBOX}/gukebox.sh" || exit 1
gb::enable_strict_mode
gb::log::info "Starting build"
```

**Migration from 0.1.0** — Importing the library now preserves your shell
options and traps. Add `gb::enable_strict_mode` after sourcing to restore
the previous behavior. It enables `errexit`, `nounset`, `pipefail` and
`errtrace` and replaces the ERR trap with a stack trace handler that
preserves the failing status. Omit it to keep your own error handling.

## Commands

```bash
# Up to four attempts, two seconds apart
gb::retry_with_constant 4 2 cp -- "$source_file" "$destination"

# Up to three attempts with increasing delay and jitter
gb::retry 3 make test

# Run at most four jobs at a time, one shell command per line
gb::run_command_file_parallel 4 jobs.txt

# Run two workers for a ten-second scheduling window
gb::run_command_parallel 2 10 sleep 1
```

Pass a command and separate arguments to preserve spaces and glob characters.
A single command string and each line in a job file are evaluated as Bash
code. Only use trusted shell code in those forms.

Parallel jobs run in subshells with standard input from `/dev/null`. Their
output and worker logs can interleave. A duration of zero runs indefinitely.
A positive duration stops new launches at the deadline and waits for jobs
already running. A job that never finishes can therefore delay return.
Both pools keep running after job failures and return a nonzero worker
status if any job failed. Blank lines and empty job files are allowed.

## Files and Git

- `gb::copy_tree_struct SRC DST [yes|no]` creates the directory tree under
  `DST/<source name>`. Use `yes` to skip hidden subdirectories. Keep DST
  outside SRC.
- `gb::copy_tree_mod SRC DST` copies permissions for matching regular files.
- `gb::fast_delete DIR` permanently empties an existing directory using
  rsync. Check the target first. Empty paths, filesystem root aliases and
  directories containing the temporary directory are rejected.
- `gb::git::show_root`, `gb::git::get_last_tag` and
  `gb::git::count_commits_ahead_last_tag` inspect the current checkout.
  The tag helpers use reachable annotated tags.

## Development

Use Python 3.10–3.12 and install ShellCheck, shfmt, rsync and Git.
Run these commands from the repository root in a virtual environment.

```bash
python -m pip install -r requirements-dev.txt
make lint
make test
```

Pushes and pull requests run the shell syntax, ShellCheck, shfmt and Ruff
checks alongside the test matrix. Git tests build temporary repositories
and require no tags or history in the CI checkout.
