---
name: mkultra
description: Use when writing or changing a mkultra.md file or its run() steps, running MKUltra builds, investigating MKUltra caching, or fixing MKUltra errors.
license: Apache-2.0
---

<!-- Copyright (c) 2026 Sakura Industries LLC. SPDX-License-Identifier: Apache-2.0 -->

This is the guide of MKUltra `{{mkultra_version}}`; `mku skill` prints the installed one's guide.

## Mental model

* MKUltra is a Linux build engine.
  A `mkultra.md` file is Markdown whose fenced `starlark` blocks with a name, such as `starlark lint tags=[ci] runnable`, are tasks.
* A task is a Starlark program that runs from top to bottom on every build.
  Each `run()` call is one step: one command, run directly without a shell, and traced with its whole process tree.
* MKUltra records every path that the command touched and how
  (read, probe, list, write, exec, xattr), with its exit status and its output.
* The step key hashes what is known before the command runs, such as the task program and the modules it loads,
  the working directory, the arguments, the environment, `stdin`, and the `ignore` and `track` patterns.
* The cache check compares every recorded path with the file system.
  If everything matches, the step is a cache hit: `run()` returns the recorded exit status and output, and nothing runs.
  When every difference is on an output that the command only wrote,
  MKUltra restores the missing or modified outputs from the cache instead of running the command; any other difference runs it.
* `env` starts empty, and the environment is part of the step key: inherit only what the task needs,
  such as `env.inherit("PATH", "HOME")`.
* `expect`, `network`, `sockets` and `inline_shell_reason` are not part of the step key.

## Rules

* One `run()` for each command.
  Lists in positional arguments expand in place: `run("cargo", "test", task.args, expect=[0])`.
* Check every exit: pass `expect=[0]`, or the codes you accept, or check `result.rc` and call `fail()`.
  A non-zero exit that nothing checks is unchecked.
* Download with `fetch(url, "tmp/tool.tar.gz", sha256="...")`, not with `curl` or `wget` in a step.
* Chain steps through files under `tmp/` or through `stdin=`, never through pipes:
  `run("b", stdin=run("a", expect=[0]).stdout, expect=[0])`, `fs.write("tmp/a.txt", result.stdout)` in place of `>`,
  and `stdin=fs.file("tmp/a.txt")` to read a file.
  `.stdout` is text, so chain binary output with `stdin=result.stdout_bytes`.
* Put the logic in Starlark: `if` on `result.rc` or `fs.exists()`, a `for` loop with one `run()` for each item,
  `cwd="web"` in place of `cd`, `env={"VAR": "value"}` or `env.set()` in place of `export`, and `fs.glob()` for globs.
* The network is denied by default.
  Give `network` only to the step that needs it, as an allow-list of hostnames or `PROTO:HOST:PORT` rules,
  such as `network=["index.crates.io", "static.crates.io"]`, in preference to `network=True`.
  A rule without a port means port 443, so SSH needs a rule such as `TCP:github.com:22`.
  Loopback (`127.0.0.1`, `::1`), such as a test's own local server, is denied like any other address and needs a rule.
* Connections to Unix sockets are refused softly by default, and `network` never covers them.
  Allow them with `sockets`, glob patterns over the resolved socket path, such as `sockets=["/run/user/*/ssh-agent.socket"]`.
* A shell with an inline script, such as `run("sh", "-c", "...")`, fails the task unless it gives `inline_shell_reason`,
  at least 20 characters that say why.
  It is a last resort: use it only when the shell itself is the subject, or when plain steps would be clearly worse.
* Ignore only disposable tool caches with `ignore=[...]`; never sources, manifests or lockfiles.
* A side-effecting task, such as a release, is `runnable` with `cache=never` and no `tags=`, so no build runs it.
* Use `untraced=True` for test suites that use `ptrace` themselves.

## Structuring a build

* Prefer several small tasks to one large one.
  MKUltra learns the order between tasks from what each reads of what another wrote, so you declare no dependency.
  Parallel builds are planned and will run independent tasks at once; the `run()` calls of a task always run in order.
  Where a target can be one task or three, prefer three, unless its steps must stay in sequence.
* Put a `mkultra.md` in each directory or component that it builds, not one master file.
  MKUltra finds every `mkultra.md` in the current directory and below, and a build started in a directory builds only that tree.
  Paths are relative to the task's directory, but a module's `load()` is relative to the module.
* Use the standard library where it covers the job: `stdlib/language/`
  (Rust, Python, Typst), `stdlib/service/` (GitHub), `stdlib/os/` (Linux) and `stdlib/tool/` (mise, containers, MKUltra).
  It is not built into MKUltra: `load()` it by path or as a remote module pinned with `?ref=`.
* Put the logic that several tasks share in Starlark functions in a module that they `load()`, such as `build/common.star`.

## Workflow

* `mku list` lists the runnable tasks and the build tags.
  `mku run <name> --help` and `mku build <tag> --help` print their documentation.
* `mku build fix ci` is the usual gate: the fixers, then everything that CI checks.
  Use the project's own tags, and run it after your last edit.
* `mku run <name>` runs one runnable task and streams its output.
* A failed build prints a block for each failed task.
  Each output stream shows at most its last 40 lines,
  with an `mku why <mkultra.md:line>` pointer to the full output when it was cut.
* `mku why <name>` explains why each command ran or was cached, and shows the whole stored output of each step.
  `mku why -v <name>` adds the values of the environment variables that changed and the `stdin` text.
  `mku why --inline-shell-reasons` lists every inline-shell reason for review.
* `mku build --explain <tag>` prints the full cache decision of every command.
  `-v` also prints cached steps and the output of each command that runs.
* Before writing a task for an unfamiliar tool, probe it:
  `mku execute --compact --output=deps.txt -- <command>` traces it and reports every path that it touched.

## Common errors

* ``network call denied: connect to TCP 127.0.0.1:9 by /usr/bin/curl (process 845362): not allowed``:
  the command tried to reach an address that its `network` rules do not allow, and `network=False` is the default.
  MKUltra killed the command and stopped the build, and recorded nothing.
  Add the host to that step's `network` list.
* A refused Unix socket: the command got `ECONNREFUSED`, and the build went on.
  `mku why <name>` lists it under `sockets refused:`; add its resolved path to `sockets` if the command needs it.
* ``this call runs `sh` with an inline script given with `-c` and gives no inline_shell_reason``: rewrite the call as steps;
  add a reason only when that is clearly worse.
* ``exit code 1, which `expect` does not accept``: the failure block shows the command, its exit and its output.
* ``warning: 2 unchecked non-zero exits (--fail-unchecked fails them)``: a `run()` without `expect` exited non-zero.
  Add `expect` or check `result.rc`.
* A program name without `/` is looked up in the task environment's `PATH`, so a bare name needs `env.inherit("PATH")`.
* A step that runs again unexpectedly: `mku why <name>` lists every changed path with its access kind; if it is a tool's own cache,
  add it to `ignore`.

## Documentation

* [The mkultra.md file](https://sakura-industries-llc.github.io/mkultra/guide/mkultra-md/)
* [Caching](https://sakura-industries-llc.github.io/mkultra/guide/caching/)
* [Recommended usage](https://sakura-industries-llc.github.io/mkultra/guide/recommended-usage/)
* [Observing a command](https://sakura-industries-llc.github.io/mkultra/guide/execute/)
* [The Starlark API](https://sakura-industries-llc.github.io/mkultra/reference/starlark/)
* [The command line](https://sakura-industries-llc.github.io/mkultra/reference/command-line/)
