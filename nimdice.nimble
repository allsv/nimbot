import std/strutils

version     = "0.1.0"
author      = "allsv"
description = "Dice notation parser and roller for any dice-based TTRPG, with Nimble rules"
license     = "Unlicense"
srcDir      = "src"

requires "nim >= 2.2.14"
requires "silky"
requires "pixie >= 6.1.0"
requires "harfnim >= 0.4.0"

task hooks, "Build the commit linter and enable the git hooks":
  exec "nim c -d:release --hints:off -o:bin/commitlint tools/commitlint.nim"
  exec "git config core.hooksPath .githooks"

task bench, "Run benchmarks":
  exec "nim r -d:danger --hints:off --path:src bench/brng.nim"

task bake, "Bake the dice face images":
  exec "nim r -d:release --hints:off --path:src tools/bake.nim assets/dice"

proc bakeIfMissing() =
  ## The dice faces are generated, not committed; enby and its tests need them.
  if not dirExists("assets/dice") or listFiles("assets/dice").len == 0:
    exec "nim r -d:release --hints:off --path:src tools/bake.nim assets/dice"

task enby, "Run the enby GUI":
  bakeIfMissing()
  # Builds bin/enby first; run that directly afterwards to skip the compile.
  exec "nim c -d:release --hints:off --path:src -o:bin/enby apps/enby/enby.nim"
  exec (when defined(windows): "bin\\enby" else: "bin/enby")

task bot, "Build the bot's WebAssembly for the Worker":
  # danger goes on the command line: set in wasm.nims it is read too late
  exec "nim c -d:danger --hints:off --nimcache:nimcache/bot " &
    "-o:apps/nimbot/worker/nimbot.wasm apps/nimbot/wasm.nim"

# Both need DISCORD_APP_ID set; they ask for the bot token with hidden typing
# unless DISCORD_TOKEN is set.
task register, "Register the slash commands for every server and account":
  exec "nim r -d:ssl --hints:off --path:src tools/register.nim"

task emojis, "Bake and upload the dice emojis to Discord":
  exec "nim r -d:ssl -d:release --hints:off --path:src tools/emoji.nim upload"

task test, "Run the tests":
  bakeIfMissing()
  # nimble's own test runner cannot see silky installed at a commit
  for f in listFiles("tests"):
    let name = f.rsplit({'/', '\\'}, 1)[^1]
    if name.startsWith("t") and name.endsWith(".nim"):
      exec "nim c -r --hints:off --path:src " & f
