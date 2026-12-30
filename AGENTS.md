# Agent guide for MKUltra

MKUltra is a Linux build engine written in Rust. [architecture.md](architecture.md) is the approved spec: it records every decision,
and its "Implementation plan" section defines the phases in order.
Implement it as written, and raise anything it leaves open instead of guessing.

## Quality gate

MKUltra has no Justfile: it builds itself with the build tasks that [mkultra.md](mkultra.md) defines.
Run `mku build fix ci` from the worktree after your last edit.
It must pass.
It is the only gate, and no other command stands in for it.
With an MKUltra built from this tree, its last line says how the build ended,
such as `build failed: 40 tasks, 1 failed, 3 ran, 37 cached  2m05s`; the block of each failing task comes before it,
with the last 40 lines of its output, and `mku why <name>` shows that task's whole output.
Use `./bootstrap.sh` to build and install MKUltra and its pinned tools on a new checkout.
MKUltra builds with itself, so the gate runs the installed MKUltra.
When a change to MKUltra is needed for the gate to pass,
because the build tasks use a new feature or the installed MKUltra is otherwise too old for the worktree,
run `./bootstrap.sh` from the worktree first, so that the installed MKUltra is built from the worktree, and then run the gate.

* `mku run sort-dictionary` sorts `.config/dictionaries/project.dic` case-insensitively and removes duplicates.
* `mku build fix` runs the automated fixers.
* `mku build ci` checks dictionary order and formatting, runs lints and tests, builds docs,
  checks dependency policy and builds release binaries.

Cargo can refresh `Cargo.lock` during builds, and `Cargo.lock` is committed.
Tasks can load settings from the optional root `.env`.
It holds one machine's settings, so never commit it.
If a seccomp filter refuses calls before MKUltra's tracer sees them,
`MKULTRA_TEST_SKIP_BLOCKED_SYSCALLS=1` there skips their checks.

## Rules

* Every Rust source file, `build.rs` and tests included, starts with this header, above any `//!` documentation:
  `// Copyright (c) 2026 Sakura Industries LLC.`, then `//`, then `// SPDX-License-Identifier: AGPL-3.0-only`.
* Every file under `stdlib/` is licensed under Apache-2.0, not AGPL-3.0-only,
  so it starts with `# Copyright (c) 2026 Sakura Industries LLC.`, then `#`, then `# SPDX-License-Identifier: Apache-2.0`.
* Every file under `crates/mkultra/skill/` is licensed under Apache-2.0, not AGPL-3.0-only, and has no AGPL header:
  a skill there carries `license: Apache-2.0` in its frontmatter,
  then `<!-- Copyright (c) 2026 Sakura Industries LLC. SPDX-License-Identifier: Apache-2.0 -->` after the frontmatter.
  Keep `crates/mkultra/skill/SKILL.md` ideally under 8,000 bytes without overfitting; tests enforce a hard cap of 10,000 bytes.
* `.agents/skills/mkultra/SKILL.md` is also Apache-2.0: it is the stub that `mku skill --install .agents/skills` writes,
  and it is never edited by hand.
  After a change of `crates/mkultra/skill/stub.md`, run that command again with `--force`.
  An agent that works on a `mkultra.md`, the build or an MKUltra error runs `mku skill` first.
* Add spelling words only by appending lines to `.config/dictionaries/project.dic`, one canonical form per line.
  Never sort or rewrite the file by hand; the build task sorts it and removes duplicates.
* Tests never use the real cache: every test that runs the engine
  or the `mku` binary sets `MKULTRA_CACHE_DIR` to a temporary directory and gives each child process an explicit environment.
* Tests never use the real network: `mkultra-core` tests use the fake fetcher of `mkultra-fetch`,
  and the tests of `mkultra-fetch-net` and the end-to-end tests of the `mkultra` crate use loopback servers that they start
  and local repositories that they create, reached through `git+file://`.
* The documentation site in `docs/` is a Zola site, whose pages link to each other with `@/` links.
  Its build output, `docs/public/`, is ignored by Git.
