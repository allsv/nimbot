import std/unittest
import nimdice/[ast, eval, parser, rng]
import scripted

proc run(s: string, dice: openArray[int], p = prNone): RollResult =
  var sc = Scripted(values: @dice)
  let parsed = parseRoll(s, p)
  check parsed.ok
  let r = evaluate(parsed.val, sc)
  check r.ok
  if r.ok: result = r.val[0]
  check sc.values.len == 0

proc evalErr(s: string): string =
  var rng = initRng(1)
  let r = evaluate(parseRoll(s, prNone).val, rng)
  check not r.ok
  if not r.ok: result = r.err.msg

test "sum and arithmetic":
  check run("2d6+3", [4, 5]).total == 12
  check run("7/2", []).total == 3
  check run("-7/2", []).total == -4
  check run("-d6", [4]).total == -4
  check run("(1+2)*3", []).total == 9

test "keep, drop":
  check run("2d20k", [7, 15]).total == 15
  check run("2d20kl", [7, 15]).total == 7
  check run("4d6dl", [6, 1, 3, 2]).total == 11
  check run("4d6dh2", [6, 1, 3, 2]).total == 3
  let r = run("3d6dl", [2, 5, 2])
  check dfDropped in r.trace.dice[0].flags
  check dfDropped notin r.trace.dice[2].flags

test "explode chains and compound":
  let r = run("2d6e", [6, 2, 6, 3])
  check r.total == 17
  check r.trace.dice.len == 4
  check dfFromExplosion in r.trace.dice[2].flags
  check run("d6ec", [6, 6, 2]).trace.dice[0].value == 14
  check run("d10e8", [9, 3]).total == 12

test "reroll once vs until":
  check run("d6r", [1, 1]).total == 1
  check run("d6rr", [1, 1, 4]).total == 4
  check run("d6r2", [2, 5]).total == 5

test "success and failure counting":
  check run("5d10s8f1", [9, 8, 1, 5, 10]).total == 2
  check run("4d6s5", [5, 6, 1, 4]).total == 2

test "physical dice":
  let p = run("d%", [5, 7])
  check p.total == 57 and p.trace.dice[0].faces == @[5, 7]
  check run("d%", [10, 10]).total == 100
  check run("d%", [10, 3]).total == 3
  check run("d3", [5]).total == 3
  check run("d5", [10]).total == 5
  check run("d66", [3, 2]).total == 32
  check run("4dF", [1, 3, 5, 6]).total == 1

test "vs and repeat":
  check ocPass in run("d20+5 vs 15", [10]).outcomes
  check ocFail in run("d20 vs 15", [3]).outcomes
  var sc = Scripted(values: @[1, 2, 3])
  let r = evaluate(parseRoll("d6 x3", prNone).val, sc)
  check r.ok and r.val.len == 3 and r.val[2].total == 3

test "review focus: errors not crashes":
  check evalErr("d6/0") == "division by zero"
  check evalErr("1000d1000000*1000d1000000*1000d1000000") ==
    "result too large"
  check evalErr("1000d6 x11") == "at most 10000 dice per roll"

test "review fixes: totals are 64-bit on every target":
  check typeof(RollResult().total) is int64
  check typeof(DieRoll().value) is int64

test "audit fixes: drops pick the earliest die on ties":
  let low = run("4d6dl2", [3, 1, 1, 5])
  check dfDropped in low.trace.dice[1].flags and dfDropped in low.trace.dice[2].flags
  check low.total == 8
  let high = run("3d6dh", [6, 2, 6])
  check dfDropped in high.trace.dice[0].flags
  check dfDropped notin high.trace.dice[2].flags
  let keep = run("4d6k2", [4, 6, 4, 1])
  check keep.total == 10
  check dfDropped in keep.trace.dice[0].flags and dfDropped notin keep.trace.dice[2].flags

suite "plain rolls mark the highest and lowest faces":
  test "every kept die at its highest or lowest face is marked":
    let r = run("3d6", [6, 1, 3])
    check dfMax in r.trace.dice[0].flags and dfMin in r.trace.dice[1].flags
    check r.trace.dice[2].flags * {dfMax, dfMin} == {}
    check r.outcomes == {}  # three dice decide this roll, not one

  test "a roll decided by one die says so":
    check ocTop in run("d20+5", [20]).outcomes
    check ocBottom in run("d20+5", [1]).outcomes
    check ocTop in run("2d20kh", [20, 3]).outcomes   # one kept die
    check run("d20+5", [20]).total == 25              # no rule effect

  test "dropped dice are not marked":
    let r = run("4d6dl", [1, 6, 3, 4])
    check r.trace.dice[0].flags * {dfMax, dfMin} == {}
    check dfMax in r.trace.dice[1].flags

  test "every die kind knows its range":
    check dfMax in run("d1", [1]).trace.dice[0].flags
    check dfMin notin run("d1", [1]).trace.dice[0].flags
    check dfMax in run("dF", [6]).trace.dice[0].flags
    check dfMin in run("dF", [1]).trace.dice[0].flags
    check dfMax in run("d%", [10, 10]).trace.dice[0].flags   # 00 + 0 = 100
    check dfMax in run("d66", [6, 6]).trace.dice[0].flags
    check dfMin in run("d66", [1, 1]).trace.dice[0].flags

  test "nimble rolls keep their own rules":
    # the 6 crits and rolls one more die (the 4) under Nimble rules
    let r = run("3d6", [6, 1, 3, 4], prHomebrew)
    for d in r.trace.dice: check d.flags * {dfMax, dfMin} == {}
