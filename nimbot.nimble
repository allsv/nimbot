version     = "0.1.0"
author      = "allsv"
description = "Dice roller, test GUI and Discord bot for Nimble TTRPG"
license     = "Unlicense"
srcDir      = "src"

requires "nim >= 2.2.14"

task hooks, "Build the commit linter and enable the git hooks":
  exec "nim c -d:release --hints:off -o:bin/commitlint tools/commitlint.nim"
  exec "git config core.hooksPath .githooks"
