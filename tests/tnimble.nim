import std/unittest
import nimdice/[ast, eval, nimble, parser, rng, syntax]
import scripted

proc run(s: string, dice: openArray[int], p: Profile): RollResult =
  var sc = Scripted(values: @dice)
  let parsed = parseRoll(s, p)
  check parsed.ok
  let r = evaluate(parsed.val, sc)
  check r.ok
  if r.ok: result = r.val[0]
  check sc.values.len == 0

test "advantage levels cancel":
  check advLevel(1, 0) == 1
  check advLevel(3, 1) == 2
  check advLevel(0, 2) == -2
  check advLevel(0, 0) == 0

test "check: advantage keeps the high d20, nat 20 flagged":
  let r = run("d20+3 adv", [4, 20], prHomebrew)
  check r.total == 23 and ocNat20 in r.outcomes

test "check: disadvantage, nat 1":
  check ocNat1 in run("d20 dis", [1, 15], prBook).outcomes

test "check: 2d20 without a word sums both":
  let r = run("2d20", [20, 3], prBook)
  check r.total == 23 and ocNat20 in r.outcomes

test "book: primary 1 misses":
  let r = run("2d6+2", [1, 6], prBook)
  check ocMiss in r.outcomes and r.total == 0

test "book: primary is the leftmost kept die":
  let r = run("2d6 adv", [1, 5, 4], prBook)
  check ocMiss notin r.outcomes and r.total == 9

test "book: only the primary crits, follow-ups and vicious dice crit too":
  let r = run("2d6 vic", [6, 6, 6, 3, 2, 4], prBook)
  # primary 6 crits -> follow-up 6 and vicious 3; that 6 crits -> 2 and
  # vicious 4; the second original 6 is not the primary, so no crit
  check r.total == 6 + 6 + 6 + 3 + 2 + 4
  check ocCrit in r.outcomes

test "book: open lifts a 1 and a max-1":
  check ocMiss notin run("d6 open", [1], prBook).outcomes
  check ocCrit in run("d6 open", [5, 2], prBook).outcomes

test "homebrew: every max explodes, original 1s drop":
  let r = run("3d6", [6, 1, 4, 1], prHomebrew)
  # 6 crits -> follow-up 1 (counts); original 1 dropped
  check r.total == 6 + 4 + 1

test "homebrew: vicious rolls two follow-ups, they are vicious too":
  let r = run("d6 vic", [6, 6, 2, 3, 4], prHomebrew)
  # 6 -> follow-ups 6, 2; that 6 -> follow-ups 3, 4
  check r.total == 6 + 6 + 2 + 3 + 4

test "nomiss and nocrit":
  check run("d6 nomiss", [1], prHomebrew).total == 1
  check run("d6 nocrit", [6], prBook).total == 6

test "atk reads a d20 as damage":
  let r = run("atk d20+35", [20, 4], prBook)
  check ocCrit in r.outcomes and r.total == 59

test "advantage on attack dice":
  check run("1d6 adv", [2, 5], prHomebrew).total == 5

test "terms with letters roll generically":
  check run("2d6e", [6, 1, 2], prHomebrew).total == 9

test "review focus: runaway vicious d2 stops":
  var rng = initRng(3)
  let r = evaluate(parseRoll("1000d2 vic", prHomebrew).val, rng)
  check (not r.ok) and r.err.msg == "at most 10000 dice per roll"

test "review focus: words need a nimble command":
  check parseRoll("d6 vic", prNone).err.msg ==
    "'vic' only works in /nimroll and /nimraw"

test "review fixes: nimble words need a plain dice term":
  var rng = initRng(5)
  let r = evaluate(parseRoll("2d6k1 vic", prHomebrew).val, rng)
  check (not r.ok) and r.err.msg == "'vic' needs plain dice like 2d6"
  let d3 = evaluate(parseRoll("d3 adv", prHomebrew).val, rng)
  check (not d3.ok) and d3.err.msg == "'adv' needs plain dice like 2d6"
  check evaluate(parseRoll("d20+1d6e adv", prHomebrew).val, rng).ok

test "advantage goes to the d20 when there is one":
  let r = run("1d20+1d6 adv", [4, 15, 3], prHomebrew)
  check r.total == 18
  check r.trace.children[1].dice.len == 1

test "without a d20, advantage goes to the first plain term":
  let r = run("1d4+1d6 adv", [1, 3, 5], prBook)
  # d4 rolls 1, 3 -> keeps 3 (primary); d6 rolls 5 with no extra die
  check r.total == 8 and ocMiss notin r.outcomes

test "glued advantage picks the term":
  check run("1d20+1d6adv", [4, 3, 5], prHomebrew).total == 9
  check run("1d20adv+1d6adv", [4, 15, 3, 5], prHomebrew).total == 20
  check run("1d20dis2+1d6", [9, 2, 14, 4], prHomebrew).total == 6

test "glued advantage and disadvantage cancel on their die":
  check run("1d20adv2dis", [3, 17], prHomebrew).total == 17

test "advantage goes to any level":
  # five extra d20s, the five lowest dropped
  check run("d20 adv5", [3, 9, 1, 17, 4, 12], prHomebrew).total == 17
  check run("d20 dis4", [8, 2, 15, 11, 19], prBook).total == 2

test "review focus: advantage dice count toward the term's limit":
  var rng = initRng(1)
  let r = evaluate(parseRoll("1000d6 adv", prHomebrew).val, rng)
  check (not r.ok) and r.err.msg == "at most 1000 dice in one term"
