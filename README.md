# MKUltra

![MKUltra](branding/mkultra-readme-banner-transparent.png)

[![Release build](https://github.com/Sakura-Industries-LLC/mkultra/actions/workflows/release.yml/badge.svg)](https://github.com/Sakura-Industries-LLC/mkultra/actions/workflows/release.yml)
[![Latest release](https://img.shields.io/github/v/release/Sakura-Industries-LLC/mkultra)](https://github.com/Sakura-Industries-LLC/mkultra/releases/latest)
[![Documentation](https://img.shields.io/badge/docs-online-blue)](https://sakura-industries-llc.github.io/mkultra/)

MKUltra is a **positive-space build engine** for Linux.
Instead of starting from an empty graph and asking you to declare every input by hand,
MKUltra traces every command your tasks run via Linux `ptrace` and seccomp-BPF, records everything they touch as dependencies,
and lets you carve out only what should be ignored.

Build tasks live as fenced `starlark` blocks inside `mkultra.md` Markdown files—so your build definitions
and your project documentation are the same file.

![A mku build, the same build cached, mku why and mku execute](docs/static/demo/mkultra-demo.svg)

## Quick example

Create a `mkultra.md` in your project:

````markdown
# My Project

## Tag: ci

Runs all formatting, lint, and test checks.

## Count words

Counts the words in `notes.txt` and writes the total to `out/count.txt`.

```starlark count-words tags=[ci] runnable
env.inherit("PATH")
count = run("wc", "-w", "notes.txt", expect=[0])
fs.write("out/count.txt", count.stdout)
```

## Greet

Prints a greeting. Pass a name after `--`.

```starlark greet runnable
env.inherit("PATH")
who = task.args[0] if task.args else "world"
run("echo", "hello,", who, expect=[0])
```
````

Run builds, tasks, and console-rendered Markdown help directly from the terminal:

```sh
mku list                       # List runnable tasks and build tags with doc summaries
mku build ci                   # Run all tasks tagged `ci` (second run is cached)
mku build fix ci               # Run tasks matching `fix` or `ci`
mku build ci --help            # Render `## Tag: ci` docs and matching tasks
mku run greet -- mkultra          # Run one runnable task with arguments
mku run greet --help           # Render the task's Markdown documentation
mku why count-words            # Explain why a task ran or was cached
```

## Why positive space?

Traditional build tools (Make, Bazel, Moon, Turborepo) are **negative-space** systems:
they start with an empty dependency model and require humans—or AI agents—to manually and accurately fill in every file, config,
and transitive input.
AI agents are especially poor at managing negative space
because they have to infer hidden build relationships from imperfect information.

MKUltra flips the model to **positive space**:

* MKUltra sees every file read, directory listing, `stat` probe, and executable your commands touch.
* When a step re-runs unexpectedly, `mku why <name>` tells you the exact path and access kind
  (`read`, `probe`, `list`, `exec`, `missing`).
* You carve out noise with `ignore=[...]` instead of guessing what you forgot to declare.

## Install

Download the latest Linux x86_64 binary from [GitHub Releases](https://github.com/Sakura-Industries-LLC/mkultra/releases/latest),
or build from source (requires Rust 1.100+):

```sh
cargo install --path crates/mkultra
```

### Enable shell tab completion

MKUltra ships dynamic tab completion for build tags, runnable task names (with descriptions), and `mku why` targets:

```sh
# Bash
mku completions bash >> ~/.bash_completion

# Zsh
mku completions zsh > "${fpath[1]}/_mku"

# Fish
mku completions fish > ~/.config/fish/completions/mku.fish
```

### Install the agent skill

A project that uses MKUltra should install the agent skill, so that AI agents working in it know how to use MKUltra.
The installed file is a small stub that tells the agent to run `mku skill`:

```sh
# Install the stub into the project's skills directory
mku skill --install .agents/skills

# Print the full, current guide
mku skill

# Or write a frozen copy that you can edit
mku skill > path/SKILL.md
```

## Inspect any command with `mku execute`

Before writing a task, run any program under `mku execute` to see every file it reads, probes, writes,
or executes—no `mkultra.md` or cache needed:

```sh
mku execute --output=deps.txt -- cat LICENSE
```

```text
MKUltra observation report, version 1, hierarchical
trace: complete
totals: commands 1, cached 0, processes 1, programs 1, paths 16, connections 0
paths by access: read 3, probe 12, list 0, write 0, exec 2, xattr 0

command 1: cat LICENSE
  program: /usr/bin/cat
  outcome: exited with 0
  process 1, pid 7, exited with 0
    program /usr/bin/cat: cat LICENSE
      read:
        /etc/ld.so.cache: ok
        /lib/x86_64-linux-gnu/libc.so.6: ok
        /repo/LICENSE: ok
      exec:
        /lib64/ld-linux-x86-64.so.2: ok
        /usr/bin/cat: ok
```

## Remote modules and assets

Tasks can load shared Starlark modules and fetch or vendor files and directory trees over `https`, `http`, `github`, `git+`,
and `s3` URLs:

```starlark
load("git+https://git.example.com/team/build.git//lib/go.star?ref=v3", "go_build")

env.inherit("PATH")
schema = fetch("https://example.com/schemas/v2/api.json", "build/schemas/")
run("validate", "--schema", schema.path, "api.yaml", expect=[0])
```

MKUltra caches fetched assets, checks upstream at most once per build, skips rewriting unchanged files,
and supports `mku build --offline`.
See [Fetching and vendoring](https://sakura-industries-llc.github.io/mkultra/guide/fetching/).

## Documentation

Read the [online documentation](https://sakura-industries-llc.github.io/mkultra/),
or build and preview it locally from [docs](docs):

```sh
mku build docs
zola --root docs serve
```

The architectural specification lives in [architecture.md](architecture.md).

## Development

Tool versions are pinned in [mise.toml](mise.toml).
Install [mise](https://mise.jdx.dev/getting-started.html), then bootstrap and run the quality gate:

```sh
./bootstrap.sh
mku build fix ci
```

See [mkultra.md](mkultra.md) for every check, fixer, and release task.
Machine-local overrides go in an optional, Git-ignored root `.env`
(for example, `MKULTRA_TEST_SKIP_BLOCKED_SYSCALLS=1` inside restricted containers).

## Vendored SurrealKV

MKUltra vendors [SurrealKV 1.4.0](vendor/surrealkv)
(licensed under [Apache-2.0](vendor/surrealkv/LICENSE))
with patches that eliminate background-thread panics when the OS refuses thread creation.
See [MKULTRA-PATCHES.md](vendor/surrealkv/MKULTRA-PATCHES.md).

## License

MKUltra is licensed under AGPL-3.0-only; see [LICENSE](LICENSE).
The Starlark standard library in [stdlib/](stdlib/) is licensed under Apache-2.0; see [stdlib/LICENSE](stdlib/LICENSE).
