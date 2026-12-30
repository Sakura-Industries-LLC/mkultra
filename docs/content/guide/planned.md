+++
title = "Planned features"
weight = 10
+++

This page lists the features that are planned but not built yet, and says for each what exists today.
Every page of this site marks a planned feature where it names one.

## mku graph

Planned: `mku graph` will show the learned task graph, the order in which tasks consume what other tasks write.
Today the command is parsed but not implemented: it prints that it is not wired to behavior yet and exits with status 2.
MKUltra already learns and uses the order in every build, and `mku list` lists the tasks.

## mku image

Planned: `mku image` will build container images, reusing each layer while what its steps read has not changed.
Today the command is parsed but not implemented: it prints that it is not wired to behavior yet and exits with status 2.

## mku build --parallel

Planned: `mku build --parallel` will run independent tasks at the same time, scheduled from the learned order.
Today `--parallel` is an error that exits with status 2, and `--sequential`, the default, runs one task at a time.

## Relocatable caches

Planned: letting a project that moved to another path reuse its cache entries.
Today step keys include the absolute working directory, so a moved project is built again;
output restoration already restores deleted or modified pure outputs in place when inputs are unchanged.

## The aarch64 tracer

Planned: a tracer for Linux on aarch64.
Today MKUltra traces commands only on Linux on x86_64.

## A warning for mkultra.md files that Git might ignore

Planned: a loud warning for each `mkultra.md` that Git might ignore, which a fresh checkout would lack.
Today discovery uses every `mkultra.md` that it finds, including those that Git ignores, without a warning.

## A process() builder

Planned, once a need appears: a `process()` builder that chains pending commands with `add()`, connects them with real pipes,
and runs them with `process.run([...])`.
Today each `run()` is one command: chain steps through files or [`stdin`](@/reference/starlark.md#stdin),
as [Prefer steps to inline shell scripts](@/guide/recommended-usage.md#prefer-steps-to-inline-shell-scripts) describes.
