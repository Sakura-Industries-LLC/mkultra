+++
title = "Observing a command"
weight = 6
+++

This page explains `mku execute`, which traces any command outside a build and reports every path it touched.

## Overview

`mku execute` runs a single program, traces its entire process tree, and writes an observation report to a file.
It does not require a `mkultra.md`, a repository, or a cache, and it never caches anything—every invocation runs the program.

The report lists every path accessed by the program and its child processes, along with the access kind and outcome.
By default, the report is hierarchical, showing each process, the programs it executed, and the paths each program touched.
With `--compact`, MKUltra merges observations from all processes into one deduplicated set and omits process details.
The output format is plain text unless you pass `--json`.

```sh
mku execute --output=report.txt -- make
mku execute --compact --json --output=deps.json -- cargo build
```

## What it is for

* **Diagnosing existing build systems**: Trace Make, Cargo, Go, or any other tool to see which files, binaries,
  and libraries its commands actually touch.
  Use it to track down missing dependencies, unexpected rebuilds, toolchain differences, and hidden config inputs.
* **Investigating unexpected file-system access**: Inspect what an install script, compiler, or CLI tool reads, writes, or probes.
  `mku execute` is a diagnostic tool, not a sandbox—it never restricts file-system access.
* **Debugging with an AI agent**: An agent can run a command under `mku execute`, read the structured JSON report,
  and reason about its dependencies without parsing raw `strace` logs.
* **Evaluating MKUltra before migrating a build**: `mku execute` uses the exact same tracer and access kinds as `mku build`,
  without requiring any changes to your existing build setup.
  Keep in mind that an `mku build` record of the same command can still differ: a build runs the command in its task environment,
  resolves executables using the task's `PATH`, wires `stdin` to configured text, bytes, a file, or `/dev/null`,
  pipes stdout and stderr, and filters out paths matching the step's `ignore` patterns.
  You can use `mku execute` on its own or adopt `mkultra.md` incrementally.

## Running a command

```text
mku execute --output=<file> [--compact] [--json] -- <program> [arguments...]
```

* `--output` is required, and its parent directory must already exist before the command starts.
  Relative paths are resolved against the current working directory.
* Everything after the required `--` is the program and its arguments.
  MKUltra runs the program directly without a shell; use `sh -c '...'` when you need pipelines, redirects, or shell expansion.
* If `<program>` does not contain `/`, MKUltra searches your `PATH` just as `run()` searches a task's `PATH`.
  Every directory checked during the lookup is recorded in the report under the command's first program,
  because those lookups are dependencies in a build.
  If `PATH` is unset, a program name without `/` is not found.
* Unlike a `mkultra.md` task (which starts with an empty environment),
  the program inherits your full environment unchanged and runs in your current working directory.
* The program keeps your terminal: its stdin, stdout, and stderr are inherited directly from MKUltra.
  MKUltra does not print a banner, writes nothing to stdout, and writes to stderr only for its own fatal errors.
* MKUltra waits for the entire process tree to exit before writing the report to `<file>`
  (see [`--output`](@/reference/command-line.md#mku-execute)).
  The traced program never sees the report file.
* MKUltra writes the report regardless of how the run ends—whether the program exits normally, fails, is killed by a signal,
  fails to start, or encounters a tracer error.
  If MKUltra itself is killed, the traced processes terminate with it and no report is written.
* `mku execute` never opens the cache, never acquires the cache lock, and never creates a cache directory.

## Reading a hierarchical report

Here is a report for a shell pipeline, with `PATH` restricted to `/usr/bin` for brevity:

```sh
PATH=/usr/bin mku execute --output=report.txt -- sh -c 'cat notes.txt | wc -w'
```

```text
MKUltra observation report, version 1, hierarchical
trace: complete
totals: commands 1, cached 0, processes 3, programs 3, paths 9, connections 0
paths by access: read 3, probe 5, list 0, write 0, exec 4, xattr 0

command 1: sh -c 'cat notes.txt | wc -w'
  program: /usr/bin/sh
  directory: /tmp/demo/hello
  outcome: exited with 0
  trace: complete
  process 1, pid 392913, exited with 0
    program /usr/bin/sh: sh -c 'cat notes.txt | wc -w'
      read:
        /etc/ld.so.cache: ok
        /lib/x86_64-linux-gnu/libc.so.6: ok
      probe:
        /etc/ld.so.preload: ENOENT
        /tmp/demo/hello: ok
        /usr/bin/cat: ok
        /usr/bin/sh: ok
        /usr/bin/wc: ok
      exec:
        /lib64/ld-linux-x86-64.so.2: ok
        /usr/bin/sh: ok
    process 2, pid 392915, child of process 1, exited with 0
      program /usr/bin/cat: cat notes.txt
        read:
          /etc/ld.so.cache: ok
          /lib/x86_64-linux-gnu/libc.so.6: ok
          /tmp/demo/hello/notes.txt: ok
        probe:
          /etc/ld.so.preload: ENOENT
        exec:
          /lib64/ld-linux-x86-64.so.2: ok
          /usr/bin/cat: ok
    process 3, pid 392916, child of process 1, exited with 0
      program /usr/bin/wc: wc -w
        read:
          /etc/ld.so.cache: ok
          /lib/x86_64-linux-gnu/libc.so.6: ok
        probe:
          /etc/ld.so.preload: ENOENT
        exec:
          /lib64/ld-linux-x86-64.so.2: ok
          /usr/bin/wc: ok
```

* **Header**: Shows whether the trace is complete, followed by totals
  for commands, cached commands, processes, executed (non-inherited) programs, unique paths, connections,
  and path counts by access kind.
* **Command block**: Lists the command's arguments, resolved executable, working directory, outcome, and trace status.
  If a trace is incomplete, each reason is listed under `trace:`.
  If MKUltra denied a network call—which only happens under `mku run --output`,
  since `mku execute` does not enforce network policies—the denied call appears on a `denied` line under `outcome:`.
  DNS queries made by the command appear under `names looked up:` with their answers, and soft-refused bypass calls
  (such as port 853 or resolver sockets, which `mku execute` always refuses softly)
  appear under `refused softly:` (see [names looked up](@/reference/execute-report.md#names-looked-up) and
  [soft refusals](@/reference/execute-report.md#soft-refusals)).
* **Processes**: Each process shows its sequential number
  (starting at 1 in launch order, where process 1 is the root command), PID, parent process, and exit status.
  Child processes are nested under their parent, and threads are grouped into their owning process.
* **Programs**: Each process lists every program it executed in order
  (one entry per successful `exec`, with its path and arguments).
  A forked child initially runs its parent's program, shown as `inherited` if it records any accesses before calling `exec`.
* **Paths and connections**: Under each program, paths are grouped by access kind
  (`read`, `probe`, `list`, `write`, `exec`, `xattr`) alongside `connections`.
  Each path appears once per group, followed by its observed outcomes.
* **Outcomes**: Each outcome is `ok`, a POSIX error name (such as `ENOENT`), or `unknown` if the call never returned.
  Unnamed error numbers are formatted as `errno` followed by the numeric code.

In the example above, `sh` looked up `cat` and `wc` in `PATH`, while MKUltra looked up `sh` before launching it
(attributed to `sh`).
Each program's dynamic linker is recorded as an `exec` under that program, and each probed `/etc/ld.so.preload`,
which does not exist.
A successful `exec` is attributed to the newly started program; a failed `exec` is attributed to the calling program.

Every observed path is included—even `/proc` and `/sys`—because build ignore patterns do not apply to `mku execute`.
Text reports escape backslashes and control characters (for example, a newline in a path prints as `\n`).
Invalid UTF-8 byte sequences in paths or arguments are replaced with `U+FFFD`.

## Reading a compact report

`--compact` merges observations from all processes into a single list after the command summary,
showing each path once per access kind:

```sh
PATH=/usr/bin mku execute --compact --output=compact.txt -- sh -c 'cat notes.txt | wc -w'
```

```text
MKUltra observation report, version 1, compact
trace: complete
totals: commands 1, cached 0, processes 3, programs 3, paths 9, connections 0
paths by access: read 3, probe 5, list 0, write 0, exec 4, xattr 0

command 1: sh -c 'cat notes.txt | wc -w'
  program: /usr/bin/sh
  directory: /tmp/demo/hello
  outcome: exited with 0
  trace: complete

read:
  /etc/ld.so.cache: ok
  /lib/x86_64-linux-gnu/libc.so.6: ok
  /tmp/demo/hello/notes.txt: ok
probe:
  /etc/ld.so.preload: ENOENT
  /tmp/demo/hello: ok
  /usr/bin/cat: ok
  /usr/bin/sh: ok
  /usr/bin/wc: ok
exec:
  /lib64/ld-linux-x86-64.so.2: ok
  /usr/bin/cat: ok
  /usr/bin/sh: ok
  /usr/bin/wc: ok
```

A compact report omits individual processes and contains the exact union of observations from the hierarchical report.
Use it for dependency inventories or tools that only care about what the command touched as a whole.

## Reading a JSON report

`--json` writes the same report as JSON for scripts, analysis tools, and AI agents.
It identifies its format as `mkultra-execute` and its schema version as `1`.
Hierarchical JSON reports include `processes` under each command;
compact JSON reports place `observations` and `connections` at the top level.

```sh
PATH=/usr/bin mku execute --compact --json --output=report.json -- wc -w notes.txt
```

```json
{
  "format": "mkultra-execute",
  "version": 1,
  "mode": "compact",
  "complete": true,
  "totals": {
    "commands": 1,
    "cached": 0,
    "processes": 1,
    "programs": 1,
    "paths": 6,
    "connections": 0,
    "kinds": {
      "read": 3,
      "probe": 2,
      "list": 0,
      "write": 0,
      "exec": 2,
      "xattr": 0
    }
  },
  "commands": [
    {
      "argv": [
        "wc",
        "-w",
        "notes.txt"
      ],
      "program": "/usr/bin/wc",
      "cwd": "/tmp/demo/hello",
      "cached": false,
      "outcome": {
        "kind": "exited",
        "code": 0
      },
      "complete": true,
      "denial": null,
      "incomplete": []
    }
  ],
  "task_program": null,
  "fetches": null,
  "observations": [
    {
      "path": "/etc/ld.so.cache",
      "access": {
        "read": [
          "ok"
        ]
      }
    },
    {
      "path": "/etc/ld.so.preload",
      "access": {
        "probe": [
          "ENOENT"
        ]
      }
    },
    {
      "path": "/lib/x86_64-linux-gnu/libc.so.6",
      "access": {
        "read": [
          "ok"
        ]
      }
    },
    {
      "path": "/lib64/ld-linux-x86-64.so.2",
      "access": {
        "exec": [
          "ok"
        ]
      }
    },
    {
      "path": "/tmp/demo/hello/notes.txt",
      "access": {
        "read": [
          "ok"
        ]
      }
    },
    {
      "path": "/usr/bin/wc",
      "access": {
        "probe": [
          "ok"
        ],
        "exec": [
          "ok"
        ]
      }
    }
  ],
  "connections": []
}
```

New fields may be added without bumping the version; breaking changes (removing or redefining a field) increment `version`.
See the [report reference](@/reference/execute-report.md) for every field definition.

## Outcomes and completeness

Each command ends with one of these outcomes:

* `exited`: exited normally with a status code (`outcome: exited with 0`).
* `signaled`: terminated by a signal (`outcome: signaled with 15`).
* `not_found` or `not_executable`: the executable could not be found, or was found but cannot be executed.
* `start_failed`: the executable was found, but launching it failed for another reason.
* `failed`: MKUltra or its tracer failed; the report marks the trace as incomplete.

If MKUltra could not start any process, the tree contains a single placeholder process without a PID.
Its program entry holds the name MKUltra searched for, along with every `PATH` location checked:

```text
command 1: no-such-program
  program: not found
  directory: /tmp/demo/hello
  outcome: not found: program `no-such-program` was not found in PATH
  trace: complete
  process 1, not started
    program no-such-program: no-such-program
      probe:
        /usr/bin/no-such-program: ENOENT
```

Each report states whether the trace is complete and lists every reason if it is not—such as a non-native system call interface,
an untraceable operation like `mount`, an unknown system call, a tracer failure, or another tracer-reported gap.
A report never claims a complete trace when the tracer reported otherwise.

## What MKUltra changes for the program

MKUltra never restricts which paths a program can access, but every traced command
(in `mku execute`, `mku build`, and `mku run`) starts with three adjustments:

* **No new privileges**: The command runs with Linux's `no_new_privs` flag enabled,
  so setuid programs like `sudo` cannot escalate privileges (see [getting started](@/guide/getting-started.md)).
* **No `io_uring`**: `io_uring_setup` returns `ENOSYS`, because `io_uring` operations would bypass the tracer's filter.
  Programs that support falling back to standard system calls continue working normally and remain fully traced.
* **Clean signal defaults**: The command starts with an empty signal mask and the default action for `SIGPIPE`,
  even if MKUltra itself was launched with blocked signals or `SIGPIPE` ignored.

## Terminals, signals and job control

The traced program keeps your terminal, with a few differences in signal handling and job control compared to running it directly:

* While the program runs, MKUltra ignores `SIGINT` and `SIGQUIT`
  (just like `time`), while the program receives their default behavior.
  Pressing Ctrl-C delivers `SIGINT` to the program; MKUltra waits for the process tree to exit and still writes the report.
* MKUltra forwards `SIGTERM` and `SIGHUP` to the traced program.
  Because MKUltra cannot distinguish a signal sent only to MKUltra from one sent to the whole process group,
  a group-wide `SIGTERM` or `SIGHUP` will be delivered twice.
* Any signal other than `SIGPIPE` that was already ignored when MKUltra started remains ignored for both MKUltra and the program.
* Pressing Ctrl-Z suspends both MKUltra and the traced program, and `fg` resumes both.
  A traced process may continue briefly after Ctrl-Z until its next traced system call or signal, where it pauses for MKUltra.
  Sending a stop signal directly to a traced process (such as `kill -STOP`) does not keep it stopped.

That last limitation stems from how the tracer attaches to child processes, which applies to `mku build` as well.

## Exit statuses

* **Program status**: The program's own exit code, or `128 + signal` if killed by a signal (for example, `143` for `SIGTERM`).
* **`127`**: The program was not found.
* **`126`**: The program was found but could not be executed or started.
* **`125`**: MKUltra itself failed after parsing arguments (for example, a tracer error or failure to write the report).
* **`2`**: Command-line error (such as a missing `--output` flag or a nonexistent output directory); nothing runs.

## What it does not do

`mku execute` deliberately does not:

* cache command results;
* create or modify `mkultra.md` files;
* infer dependency declarations for other build systems or migrate existing builds;
* encode tool-specific knowledge of any compiler, language, or framework;
* sandbox the program or restrict its file-system access;
* capture file contents read or written—only which paths were accessed and how;
* replace `strace` for inspecting individual system-call arguments;
* provide a graphical UI for browsing processes or dependencies.
