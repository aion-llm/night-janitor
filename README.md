# night-janitor

**Cleans up after the agents while you sleep. Asks no questions.**

```
          _____
         /     \      "Nobody touched this
        | o   o |      in three days.
        |   ~   |      Bye."
         \_____/
        __|___|__          ,
       /  |   |  \         |\
      /   |   |   \        | \
     |    |___|    |       |  |
     |   /     \   |       |  |
      \_/|     |\_/        |__|
         |_____|           ||      ____
         |  |  |           ||     /    \
         |  |  |        ~~~||~~~ |  []  |
        _|  |  |_      ~~~~~~~~~~\______/
       (__) | (__)        mop      bucket
```

AI agent setups tend to leave a build cache or temp directory behind for every
helper agent they start, and nothing ever removes them. They add up to tens or
hundreds of gigabytes. On one laptop, night-janitor freed about 131 GB of
leftover per-helper build caches without disturbing any live work.

## The one idea

A directory counts as dead only if **no file inside it was modified within a
minimum age** (default 24 hours). A live build or a running helper keeps
touching its files, so it is never removed. No process lists, no lock files,
no guessing: just modification times.

## Status

The logic is small and was read line by line before release. `test.sh` exercises both the dry-run path and the delete path (`--apply`) on throwaway directories. Still try it on a scratch folder first.

## Usage

Single file, Python 3 standard library only.

```
night-janitor [--apply] [--min-age 24h] [--exclude GLOB] [--max-delete N] [--min-size SIZE] [--config FILE] [-q | -v | --json] ROOT...
```

For each `ROOT`, its immediate child directories are considered. A child is
stale if the newest mtime of any file inside it is older than `--min-age`.

```
night-janitor /var/tmp/agents                  # dry run: list what would go, with sizes and a total
night-janitor --apply /var/tmp/agents          # really delete the stale children
night-janitor --min-age 6h --apply /var/tmp/agents /data/build-caches
night-janitor --exclude 'keep-*' /var/tmp/agents
```

- **Dry run is the default.** Only `--apply` deletes.
- `--min-age` takes `30m`, `6h` or `2d`.
- `--exclude GLOB` skips children whose name matches; repeatable.
- `--max-delete N` stops after N removals; a cap for unattended runs.
- `--min-size SIZE` (`500k`, `100M`, `2G`) leaves stale children smaller than that alone.
- `--json` prints one JSON object (`would_remove` or `removed`, each with its `bytes` and `idle_seconds`; `kept`, `count`, `bytes`, `errors`, `exit`) instead of text. It cannot be combined with `-q` or `-v`.
- `--config FILE` reads defaults from a file of `key = value` lines, so a cron line stays short:

  ```
  # /etc/night-janitor.conf
  min-age = 2d
  exclude = keep-*
  max-delete = 50
  root = /var/tmp/agents
  ```

  Keys are `min-age`, `min-size`, `exclude`, `max-delete` and `root` (`exclude` and `root` may repeat). The command line wins over the file. There is no `apply` key: deleting has to be asked for on the command line, every time.
- `-q` prints only the summary line (and errors), which keeps a cron log short.
- `-v` also lists kept children and why (excluded, or touched how long ago).
- Ends with a one-line summary. Exit code is 2 if any ROOT was refused, 1 if a child could not be read or removed.

### Cron

Every night at 03:17, remove anything untouched for two days:

```
17 3 * * * /usr/local/bin/night-janitor --apply --min-age 2d /var/tmp/agents >> "$HOME/.night-janitor.log" 2>&1
```

Run it by hand without `--apply` first and read the list.

`examples/` has a commented `night-janitor.conf`, a systemd service and timer and a launchd plist. `completions/` has bash and zsh completions, and `man/night-janitor.1` is a man page.

## Safety

- Dry run unless you pass `--apply`.
- Refuses `/`, your home directory, well-known system directories such as `/usr/local/bin`, and any ROOT with fewer than 3 path
  components. Refuses a ROOT that is itself a symlink.
- Never follows symlinks: a symlinked child is skipped, and links inside a
  child are removed as links, never deleted through.
- Skips any child that holds a file with an mtime in the future (clock trouble
  or something odd is going on, so it is left alone).
- An empty child is judged by the directory's own mtime.
- Any error on one child is reported, that child is skipped, and the run goes on.
- Only immediate children of a ROOT are ever removed, never the ROOT itself.
- `test.sh` checks every rule above using temporary directories only.

Point it at a directory of disposable per-helper caches, not at a directory
that holds things you care about. Age is the only signal it uses.

## Tests

```
./test.sh
```

Builds trees in `mktemp` directories (stale, live, symlink, empty and
future-mtime children), checks that a dry run deletes nothing and that
`--apply` removes exactly the stale ones.

## License

MIT. Part of [aion-llm](https://github.com/aion-llm).
