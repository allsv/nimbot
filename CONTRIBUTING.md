# Contributing

## Setup

```sh
nimble hooks   # build the commit linter and enable the git hooks
nimble test    # run the test suite
```

The hook uses the linter binary that `nimble hooks` built, so if you
change `tools/commitlint.nim`, run `nimble hooks` again.

I develop on Nim 2.4.2, but the code also has to compile on 2.2.14,
currently considering `nlvm` and that's the version it's built on.

## Branches

`main` only gets releases, and every release is tagged (`v0.1.0` and so
on). Day-to-day work goes into `develop`.

For a change, branch off `develop` with a `feat/...`, `fix/...`, etc. name,
open a pull request into `develop` and squash-merge it. At the end of a
milestone, `develop` is merged into `main` with a normal merge commit and
tagged.

## Commits

[Conventional Commits 1.0](https://www.conventionalcommits.org/en/v1.0.0/):
`type(scope): description`, with the header kept to 72 characters - encouraged.
Allowed types are `feat`, `fix`, `docs`, `style`, `refactor`, `perf`,
`test`, `build`, `ci`, `chore` and `revert`. The PR title ends up as the
squash commit message, so it has to follow the same format.
Keep commit messages snappy and meaningful, no one wants to read an essay.

## Code style

Following the [Nim Standard Library Style Guide](https://nim-lang.org/docs/nep1.html) wherever possible:
lines up to 80 characters, 2-space indent, `PascalCase` for types,
`camelCase` for everything else, and `std/` in front of standard library
imports. Use `--styleCheck:error` so the compiler catches naming mistakes.

Don't comment what the code already says. A comment is for context, or
for why something was done a certain way. Exported symbols get a `##`
doc comment; anything else gets a one-line `#` when it needs one. If you
take a shortcut you know has limits, mark it with
`# shortcut: <limit>, <when to upgrade>`.