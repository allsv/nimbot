import std/[strutils, unittest]
import nimdice/[commands, message, rng]
import scripted

test "crit result":
  var sc = Scripted(values: @[6, 2, 4])
  let m = runCommand("/nimroll d6", sc)
  check m.command == "/nimroll"
  check m.accent == acCrit
  check m.blocks[0].dice[0].face == "d6-6"
  check m.blocks[0].dice[0].state == dsPositive
  check "## Total 8" in m.blocks[1].markdown
  check "★ CRIT" in m.blocks[1].markdown
  check "-# d6 · [**6**, 2]" in m.blocks[1].markdown
  check m.blocks[^1].buttons[0] == ("Roll again", "roll:/nimroll d6")

test "dropped dice are struck":
  var sc = Scripted(values: @[6, 1, 3, 2])
  let m = runCommand("/roll 4d6dl", sc)
  check "[6, ~~1~~, 3, 2]" in m.blocks[1].markdown
  check m.blocks[0].dice[1].state == dsDropped
  check m.accent == acNeutral

test "nat 1 and pass or fail":
  var sc = Scripted(values: @[1, 15])
  let m = runCommand("/nimraw d20+4 dis", sc)
  check m.accent == acMiss and "✖ NAT 1" in m.blocks[1].markdown
  var sc2 = Scripted(values: @[12])
  check "PASS" in runCommand("/roll d20 vs 10", sc2).blocks[1].markdown

test "each repeat is a row of its own, with dividers between":
  var sc = Scripted(values: @[1, 1, 1, 5, 2, 4])
  let m = runCommand("/roll 2d6 x3", sc)
  var kinds: seq[BlockKind]
  for b in m.blocks: kinds.add b.kind
  check kinds == @[bkText, bkDice, bkText, bkSeparator, bkDice, bkText,
                   bkSeparator, bkDice, bkText, bkButtons]
  check m.blocks[0].markdown == "-# 2d6 x3"
  check m.blocks[1].dice.len == 2
  check m.blocks[2].markdown == "**Total 2** · [1, 1]"
  check m.blocks[5].markdown == "**Total 6** · [1, 5]"

test "review focus: huge rolls stay readable":
  var rng = initRng(1)
  let m = runCommand("/roll 1000d6", rng)
  check m.blocks[0].dice.len == 40 and m.blocks[0].more == 960
  check "## Total" in m.blocks[1].markdown

test "review focus: not a command":
  var rng = initRng(1)
  for line in ["2d6", "/foo 2d6"]:
    let m = runCommand(line, rng)
    check m.accent == acMiss
    check "Start with /roll, /nimroll or /nimraw" in m.blocks[0].markdown

test "review focus: error marker under the character":
  var rng = initRng(1)
  let m = runCommand("/roll 2d6+", rng)
  check m.accent == acMiss
  check "2d6+\n    ^" in m.blocks[0].markdown
  check "expected a number, a die or '('" in m.blocks[0].markdown
  check m.blocks.len == 1

test "no roll again button past discord's 100-character limit":
  var rng = initRng(1)
  let m = runCommand("/roll " & "1+".repeat(60) & "1", rng)
  check m.blocks[^1].kind != bkButtons

suite "review fixes":
  test "huge calculations are capped":
    var rng = initRng(2)
    for line in ["/roll 1000d1000kh1", "/roll 10d1000*1000d1000"]:
      let m = runCommand(line, rng)
      var size = 0
      for b in m.blocks: size += b.markdown.len
      check size <= 3500
      check "… +" in m.blocks[1].markdown

  test "a hundred repeats stay within discord's component limit":
    var rng = initRng(3)
    let m = runCommand("/roll d6 x100", rng)
    var rows, dividers = 0
    for b in m.blocks:
      if b.kind == bkDice: inc rows
      if b.kind == bkSeparator: inc dividers
    check rows == 15 and dividers == 14
    let rest = m.blocks[^2].markdown
    check rest.startsWith("-# +85 more rolls: ")
    check rest.count(", ") == 84

  test "labels and operators are escaped":
    var rng = initRng(4)
    let m = runCommand("/roll 2d6*2 [**hi**]", rng)
    check "\\*\\*hi\\*\\*" in m.blocks[1].markdown
    check "2d6 \\* 2" in m.blocks[1].markdown
    let e = runCommand("/roll 2d6+```", rng)
    check e.blocks[0].markdown.count("```") == 2

suite "audit fixes":
  test "the calculation keeps brackets the notation needs":
    var sc = Scripted(values: @[1])
    check "· 10 - ([1] + 2)" in runCommand("/roll 10-(d4+2)", sc).blocks[1].markdown
    var sc2 = Scripted(values: @[1, 1])
    check "· -([1, 1] + 3)" in runCommand("/roll -(2d6+3)", sc2).blocks[1].markdown
    var sc3 = Scripted(values: @[2])
    check "· 20 - (10 - [2])" in runCommand("/roll 20-(10-d4)", sc3).blocks[1].markdown
    var sc4 = Scripted(values: @[3])
    check "· 12 / (6 / [3])" in runCommand("/roll 12/(6/d4)", sc4).blocks[1].markdown
    var sc5 = Scripted(values: @[3])
    check "· 1 + [3] - 2" in runCommand("/roll 1+d4-2", sc5).blocks[1].markdown

  test "only the shown dice are prepared":
    var rng = initRng(5)
    let m = runCommand("/roll 1000d6 x10", rng)
    for b in m.blocks:
      if b.kind == bkDice: check b.dice.len == 10 and b.more == 990

  test "a roll without dice has no dice block":
    var rng = initRng(6)
    let m = runCommand("/roll 5", rng)
    check m.blocks.len == 2 and m.blocks[0].kind == bkText

test "the bar shows crits and misses first, then passes and fails":
  proc accent(line: string, faces: seq[int]): Accent =
    var sc = Scripted(values: faces)
    runCommand(line, sc).accent
  check accent("/roll d20 vs 10", @[12]) == acPass
  check accent("/roll d20 vs 10", @[5]) == acFail
  check accent("/nimraw d20 vs 30", @[20]) == acCrit   # nat 20, still short
  check accent("/nimraw d20 vs 5", @[1]) == acMiss     # nat 1
  check accent("/roll d20", @[12]) == acNeutral

test "plain rolls colour extreme dice, and the bar when one die decides":
  var sc = Scripted(values: @[20])
  let m = runCommand("/roll d20+5 vs 15", sc)
  check m.accent == acCrit
  check "★" notin m.blocks[1].markdown  # colour only, no label
  check m.blocks[0].dice[0].state == dsPositive
  var sc2 = Scripted(values: @[6, 1, 3])
  let pool = runCommand("/roll 3d6", sc2)
  check pool.accent == acNeutral
  check pool.blocks[0].dice[0].state == dsPositive
  check pool.blocks[0].dice[1].state == dsNegative
  check pool.blocks[0].dice[2].state == dsNeutral
  var sc3 = Scripted(values: @[1])
  let low = runCommand("/roll d20", sc3)
  check low.accent == acMiss and "✖" notin low.blocks[1].markdown
