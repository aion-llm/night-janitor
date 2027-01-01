# Changelog

## Unreleased
- `--json` prints one JSON object instead of text, with bytes and idle seconds per directory.

## 0.2.0
- `test.sh`, including real `--apply` tests on temp directories only.
- New options: `--config FILE`, `--min-size`, `--max-delete`, `-q`, `-v`, `--version`.
- Exit code 1 when a child could not be read or removed.
- Refuses well-known system directories as a ROOT.
- Bash and zsh completions, a man page, systemd and launchd examples, CI.

## 0.1.0
- First release: dry run by default, age-based, never follows symlinks.
