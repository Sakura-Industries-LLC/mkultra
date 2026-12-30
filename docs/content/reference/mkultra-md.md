+++
title = "The mkultra.md format"
weight = 4
+++

Reference for `mkultra.md` task blocks, build tags, task attributes, documentation binding, and configuration errors.
See [the `mkultra.md` guide](@/guide/mkultra-md.md) for a tutorial and [Starlark API](@/reference/starlark.md)
for task program functions.

## Overview

A `mkultra.md` file is standard [CommonMark][commonmark].
MKUltra executes fenced `starlark` code blocks that begin with a task name and binds their surrounding Markdown prose
as terminal help.

````markdown
# Server

## Tag: ci

Runs all continuous integration checks for the server crate.

## Lint

Runs Clippy with warnings denied.

```starlark lint tags=[ci,check] runnable
env.inherit("PATH", "HOME")
run("cargo", "clippy", "--", "-D", "warnings", expect=[0])
```
````

## File name and discovery

MKUltra reads only files named exactly `mkultra.md` in the current directory and below (including hidden directories).
Other Markdown files are ignored, and Git ignore rules are not consulted.

* Symlinks to directories are followed; a link that loops back to an ancestor is skipped with a warning.
* A `mkultra.md` reachable through multiple paths is loaded once under its first sorted path.
* Unreadable or non-UTF-8 `mkultra.md` files are [configuration errors](#configuration-errors).
* Default order: parent directories before subdirectories, sibling directories sorted by byte order, blocks in file order.

## Fences

Task blocks follow [CommonMark][commonmark] fenced code block rules:

* Three or more backticks or tildes (` ``` ` or `~~~`).
* Blocks inside lists or block quotes count; indented code blocks and nested fenced blocks do not.
* Line numbers are preserved so Starlark tracebacks point to the exact line in `mkultra.md`.

## The info string

```text
starlark <name> [tags=[a,b]] [runnable] [interactive] [cache=never] [doc="Heading Text"]
```

* The first word must be exact lowercase `starlark`.
* A bare ```` ```starlark ```` block (nothing after `starlark`) is plain Markdown documentation and produces no warning.
* The first token after `starlark` is the required **task name**
  (`[A-Za-z0-9_-]+`, case-insensitive, unique within its `mkultra.md`).
* Remaining tokens may appear in any order.
* A named block with neither `tags=[...]` nor `runnable`/`interactive` is unreachable and emits a warning.

## Build tags

`tags=[a,b]` assigns one or more build tags to a task (optional whitespace around commas).

* Tag names use `[A-Za-z0-9_-]+` and match case-insensitively (`CI` and `ci` are the same tag).
* Duplicate tags on one block are deduplicated.
* Tasks without `tags=` are never selected by `mku build`.
* `mku build fix ci` selects every task carrying `fix` or `ci`
  (each task runs once per pass);
  [`task.selected`](@/reference/starlark.md#task-selected) holds the matching canonical lowercase tags.
* `mku list fix ci` filters the listing by the same tags.
* Tags are not part of the task program and do not affect step keys.

## Tag documentation

Any Markdown heading of the form `Tag: <name>`
(at any heading level, case-insensitive on `Tag:` and `<name>`) documents build tag `<name>`:

````markdown
## Tag: fix

Runs automated formatters and dictionary sorting in place.
````

The Markdown prose under that heading (up to the next heading of the same or higher level, with `starlark` task blocks stripped) is
rendered by `mku build <tag> --help`, and its first sentence appears in `mku list` and shell tab completion.

## Task options

Attributes after `starlark <name>` (other than `tags=[...]`).
Each attribute may appear at most once per block.

### `runnable`

Marks the task runnable via [`mku run <name>`](@/reference/command-line.md#mku-run).

* Bare boolean flag; defaults to `false` when omitted.
* A task without `runnable` (and without `interactive`) cannot be invoked by `mku run`.
* Does not affect step keys.

### `interactive`

Marks the task interactive so its commands marked `run(..., interactive = True)` can take the terminal under
[`mku run`](@/reference/command-line.md#mku-run).

* Bare boolean flag; implies `runnable` (writing `runnable interactive` together is valid).
* Cannot be combined with `tags=[...]` (configuration error, exit status 2), because interactive tasks never run in `mku build`.
* Every command in an interactive task runs untraced and uncached (equivalent to `untraced = True` and `always = True`).
* Because `untraced` is part of a step key,
  adding or removing `interactive` changes step keys for commands that were not already `untraced = True`.

### `cache=never`

Runs every command of the task on every build or run that reaches it, as if each `run()` had `always = True`.

* `never` is the only accepted value.
* Dependencies are still traced and recorded.
* Does not affect step keys.

### `doc="Heading Text"`

Explicitly binds the task to a Markdown heading above its block for documentation and terminal help.

* Value must be a non-empty quoted string (`\"` and `\\` escapes supported).
* Matches headings above the block case-insensitively on plain text.
* If no matching heading exists above the block, loading fails with a configuration error.
* Does not affect step keys.

## Documentation and heading binding

MKUltra resolves each task's heading in order:

1. Explicit `doc="Heading Text"` above the block.
2. A heading above the block matching `<name>` with `-` and `_` replaced by spaces (case-insensitive).
3. The nearest heading above the block.

The Markdown prose under that heading (excluding fenced `starlark` task blocks) is rendered by `mku run <name> --help`,
and its first sentence is used by `mku list` and shell tab completion.
Multiple tasks clustered under the same heading share its documentation.

## Task identity

* In the local cache, a task is identified by the absolute path of its `mkultra.md` and its 0-based index among the tasks of
  that file.
* In `.mkultra.json`, a task is identified by `<relative-mkultra.md>#<lowercase-name>`.
* In `mku why`, a task is addressed by `<name>`
  (when in `./mkultra.md` or unique under `.`), `<subdir>/<name>`, or `<mkultra.md>:<line>`.

## Configuration errors

Any configuration error in any `mkultra.md` under the current directory stops `mku build`, `mku run`,
and `mku list` with exit status 2 before any task runs:

* Unreadable or non-UTF-8 `mkultra.md`.
* Missing or invalid task name (`[A-Za-z0-9_-]+`).
* Duplicate task name (case-insensitive) within the same `mkultra.md`.
* Invalid tag list or tag name in `tags=[...]`.
* Unknown or repeated attribute, empty value, invalid `cache=` value, or malformed `doc="..."`.
* `doc="..."` naming a heading that does not appear above the block.
* `interactive` combined with `tags=[...]`.

[commonmark]: https://spec.commonmark.org/current/#fenced-code-blocks "Fenced code blocks, in the CommonMark specification"
