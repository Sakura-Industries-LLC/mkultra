+++
title = "MKUltra"
weight = 0
+++

MKUltra is a **positive-space build engine** for Linux.
It runs [Starlark][starlark-spec] tasks defined inside `mkultra.md` Markdown files,
traces every command with Linux `ptrace` and seccomp-BPF, and records everything each command touches as its dependencies.

You never write dependency lists by hand: MKUltra observes the real inputs and lets you carve out only what should be ignored.

## A first example

Every task is a named fenced `starlark` block in a `mkultra.md` file:

````markdown
# Hello

## Tag: ci

Runs all checks required for continuous integration.

## Count words

Counts the words in `notes.txt` and saves the total to `out/count.txt`.

```starlark count-words tags=[ci] runnable
env.inherit("PATH")
count = run("wc", "-w", "notes.txt", expect=[0])
fs.write("out/count.txt", count.stdout)
```

## Greet

Greets the given name (or `world` if none is passed after `--`).

```starlark greet runnable
env.inherit("PATH")
who = task.args[0] if task.args else "world"
run("echo", "hello,", who, expect=[0])
```
````

Build tagged tasks, run named tasks, and render their Markdown docs in the terminal:

```sh
mku list                       # Show runnable tasks and build tags
mku build ci                   # First run executes `wc`; second run hits cache
mku build ci --help            # Render `## Tag: ci` docs and its tasks
mku run greet -- mkultra          # Run `greet` with `task.args = ["mkultra"]`
mku run greet --help           # Render the Markdown docs for `greet`
mku why count-words            # Explain why `count-words` ran or was cached
```

Or trace any one-off command without a `mkultra.md` or cache:

```sh
mku execute --output=report.txt -- sh -c 'cat notes.txt | wc -w'
```

## Where to go next

* **Guide**: Start with [What MKUltra is](@/guide/what-is-mkultra.md)
  (including the positive-space mental model)
  and [Getting started](@/guide/getting-started.md), then explore [Writing `mkultra.md` files](@/guide/mkultra-md.md),
  [Caching](@/guide/caching.md), [Running one task](@/guide/run.md), [Observing commands](@/guide/execute.md),
  [Fetching and vendoring](@/guide/fetching.md), [The standard library](@/guide/stdlib.md),
  and [Recommended usage](@/guide/recommended-usage.md).
* **Reference**: Look up the [Command line](@/reference/command-line.md), [`mkultra.md` format](@/reference/mkultra-md.md),
  [Starlark API](@/reference/starlark.md), [Environment variables](@/reference/environment.md),
  [`.mkultra.json`](@/reference/mkultra-json.md), [Build records](@/reference/build-report.md),
  and [Observation reports](@/reference/execute-report.md).
* **Appendices & Project**: Browse the generated [Standard library appendix](@/stdlib/_index.md)
  and [Rust API appendix](@/appendix/_index.md),
  or read [Measurements](@/project/measurements.md) and [Planned features](@/guide/planned.md).

[starlark-spec]: https://github.com/bazelbuild/starlark/blob/master/spec.md "The Starlark language specification"
