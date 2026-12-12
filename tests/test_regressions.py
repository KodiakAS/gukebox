import pytest


def test_source_preserves_options_and_traps(run_bash):
    result = run_bash("""
        set +e +u +E +o pipefail
        trap 'echo previous' ERR
        before=$(set +o; trap -p ERR)
        source "$0"
        after=$(set +o; trap -p ERR)
        [[ $before == "$after" ]]
    """)
    assert result.returncode == 0, result.stderr


@pytest.mark.parametrize("command", ["gb::err 127", "(exit 127) | true"])
def test_strict_status(run_bash, command):
    result = run_bash(f"gb::enable_strict_mode; {command}")
    assert result.returncode == 127
    assert "Exiting with status 127" in result.stderr


def test_no_variable_leaks(run_bash):
    result = run_bash("""
        message=original
        gb::upper 'two words'
        gb::lower 'TWO WORDS'
        gb::log::info hi
        gb::log::error hello world
        [[ $message == original ]]
    """)
    assert result.returncode == 0
    assert result.stdout.splitlines()[:2] == ["TWO WORDS", "two words"]


def test_fast_delete_rejects_unsafe_targets(run_bash, tmp_path):
    (tmp_path / "root").symlink_to("/")
    result = run_bash("""
        gb::enable_strict_mode
        rsync() { echo called; return 23; }
        for target in '' / // /tmp/.. root missing; do
            if gb::fast_delete "$target"; then exit 1; fi
        done
    """)
    assert result.returncode == 0, result.stderr
    assert not result.stdout


def test_fast_delete_preserves_failure(run_bash, tmp_path):
    result = run_bash("""
        mkdir target temp
        export TMPDIR="$PWD/temp"
        rsync() { return 23; }
        gb::fast_delete target
    """)
    assert result.returncode == 23
    assert not list((tmp_path / "temp").iterdir())


def test_copy_special_names(run_bash, tmp_path):
    src = tmp_path / "source dir"
    dst = tmp_path / "target"
    name = "a b\n*[1]"
    (src / name / "child").mkdir(parents=True)
    (src / name / ".hidden").mkdir()
    result = run_bash(
        'gb::enable_strict_mode; gb::copy_tree_struct "$1" "$2" yes', src, dst
    )
    assert result.returncode == 0, result.stderr
    assert (dst / src.name / name / "child").is_dir()
    assert not (dst / src.name / name / ".hidden").exists()


@pytest.mark.parametrize("value", ["", "-", ".", "1..2", "1.2.3"])
def test_invalid_numbers(run_bash, value):
    assert run_bash('gb::is_num "$1"', value).returncode == 1


@pytest.mark.parametrize(
    "args",
    [
        "retry abc",
        "retry 0",
        "retry 1.5",
        "retry_with_constant -1 2",
        "retry_with_constant 1 -1",
        "retry_with_constant 1 .",
    ],
)
def test_invalid_retry_never_runs_command(run_bash, args):
    result = run_bash(f"if gb::{args} echo executed; then exit 1; fi")
    assert result.returncode == 0
    assert not result.stdout


def test_retry_literal_args_and_exit_status(run_bash):
    result = run_bash("""
        attempt() { printf '<%s>\\n' "$@"; return 19; }
        gb::retry_with_constant 2 0 attempt 'a b' '*'
    """)
    assert result.returncode == 19
    assert result.stdout.count("<a b>\n<*>") == 2


def test_fast_delete_rejects_nested_temp_dir(run_bash):
    result = run_bash("""
        mkdir -p target/temp
        export TMPDIR="$PWD/target/temp"
        rsync() { echo called; }
        gb::fast_delete target
    """)
    assert result.returncode == 2
    assert not result.stdout
