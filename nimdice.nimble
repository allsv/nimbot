version     = "0.1.0"
author      = "allsv"
description = "Dice notation parser and roller for any dice-based TTRPG, with Nimble rules"
license     = "Unlicense"
srcDir      = "src"

requires "nim >= 2.2.14"
requires "https://github.com/treeform/silky#b3bd457b072d91050689dff74405b60e3d248d03"
requires "pixie >= 6.1.0"
requires "harfnim >= 0.4.0"

task hooks, "Build the commit linter and enable the git hooks":
  exec "nim c -d:release --hints:off -o:bin/commitlint tools/commitlint.nim"
  exec "git config core.hooksPath .githooks"

task bench, "Run benchmarks":
  exec "nim r -d:danger --hints:off --path:src bench/brng.nim"

task bake, "Bake the dice face images":
  exec "nim r -d:release --hints:off --path:src tools/bake.nim assets/dice"

task enby, "Run the enby GUI":
  if not dirExists("assets/dice") or listFiles("assets/dice").len == 0:
    exec "nim r -d:release --hints:off --path:src tools/bake.nim assets/dice"
  exec "nim r -d:release --hints:off --path:src apps/enby/enby.nim"
