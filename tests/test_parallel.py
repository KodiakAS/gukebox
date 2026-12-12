import pytest


@pytest.mark.parametrize("contents", ["", "\n  \n", "true", "true\n\ntrue\n"])
def test_file_completion(run_bash, tmp_path, contents):
    jobs = tmp_path / "job list"
    jobs.write_text(contents)
    result = run_bash(
        'gb::enable_strict_mode; gb::run_command_file_parallel 2 "$1"', jobs
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.count("START:") == contents.count("true")


def test_output_does_not_release_worker(run_bash, tmp_path):
    jobs = tmp_path / "jobs"
    jobs.write_text("echo output; sleep 0.15; touch ready\ntest -f ready")
    result = run_bash('gb::run_command_file_parallel 1 "$1"', jobs)
    assert result.returncode == 0, result.stderr
    assert "output" in result.stdout.splitlines()


@pytest.mark.parametrize("contents", ["exit 17\ntouch last", "touch last\nexit 17"])
def test_worker_failure(run_bash, tmp_path, contents):
    jobs = tmp_path / "jobs"
    jobs.write_text(contents)
    result = run_bash('gb::run_command_file_parallel 1 "$1"', jobs)
    assert result.returncode == 17, result.stderr
    assert (tmp_path / "last").exists()


def test_timed_pool_waits_for_last_jobs(run_bash):
    result = run_bash(
        """gb::enable_strict_mode
        gb::run_command_parallel 2 1 'sleep 1; echo done'
        echo returned"""
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.count("START:") == 2
    assert result.stdout.splitlines()[-3:] == ["done", "done", "returned"]


def test_zero_duration_keeps_running(run_bash):
    result = run_bash(
        """timeout 1 bash -c 'source "$0"; gb::run_command_parallel 1 0 sleep 0.1' "$0" """
    )
    assert result.returncode == 124
    assert result.stdout.count("START:") >= 2


@pytest.mark.parametrize("args", ["0 1 true", "1 -1 true", "1 1", "x 0 true"])
def test_invalid_pool_arguments(run_bash, args):
    assert run_bash(f"gb::run_command_parallel {args}").returncode == 2


def test_workers_overlap_and_wait_for_completion(run_bash, tmp_path):
    jobs = tmp_path / "jobs"
    jobs.write_text(
        "timeout 3 bash -c 'until test -f ready; do sleep 0.02; done'\n"
        "touch ready\n"
        "touch last\n"
    )
    result = run_bash('gb::run_command_file_parallel 2 "$1"', jobs)
    assert result.returncode == 0, result.stderr
    assert (tmp_path / "last").exists()


def test_timed_failure_and_literal_arguments(run_bash):
    result = run_bash("""
        fail() { sleep 1; printf '<%s>\\n' "$@"; return 21; }
        gb::run_command_parallel 1 1 fail 'two words' '*'
    """)
    assert result.returncode == 21, result.stderr
    assert result.stdout.splitlines()[-2:] == ["<two words>", "<*>"]
