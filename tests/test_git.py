import subprocess

import pytest


@pytest.fixture
def repo(tmp_path):
    def git(*args):
        subprocess.run(
            [
                "git",
                "-c",
                "user.name=Test",
                "-c",
                "user.email=test@example.org",
                "-c",
                "commit.gpgsign=false",
                *args,
            ],
            cwd=tmp_path,
            check=True,
            capture_output=True,
        )

    git("init")
    git("commit", "--allow-empty", "-m", "base")
    git("tag", "-a", "release-1.0.0", "-m", "release")
    for i in range(12):
        git("commit", "--allow-empty", "-m", str(i))
    return tmp_path


def test_git_helpers(run_bash, repo):
    result = run_bash(
        'cd "$1" && gb::git::show_root && gb::git::get_last_tag && gb::git::count_commits_ahead_last_tag',
        repo,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.splitlines() == [str(repo.resolve()), "release-1.0.0", "12"]


def test_count_without_tags(run_bash, repo):
    result = run_bash(
        'cd "$1" && git tag -d release-1.0.0 && gb::git::count_commits_ahead_last_tag',
        repo,
    )
    assert result.returncode != 0
