version     = "0.1.0"
author      = "allsv"
description = "Dice notation parser and roller for any dice-based TTRPG, with Nimble rules"
license     = "Unlicense"
srcDir      = "src"

requires "nim >= 2.2.14"

task hooks, "Build the commit linter and enable the git hooks":
  exec "nim c -d:release --hints:off -o:bin/commitlint tools/commitlint.nim"
  exec "git config core.hooksPath .githooks"

task bench, "Run benchmarks":
  exec "nim r -d:danger --hints:off --path:src bench/brng.nim"
