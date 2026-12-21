import std/unittest
import nimdice

test "one import gives the whole api":
  check HelpLines.len > 0
  var rng = initRng(1)
  for (text, profile, lo, hi) in [
      ("2d6+3", prNone, 5, 15),
      ("4d6dl x6", prNone, 3, 18),
      ("2d6+3 adv vic", prHomebrew, 0, 10_000),
      ("d20+3 adv", prBook, 4, 23),
      ("atk d20+35", prBook, 0, 10_000)]:
    let parsed = parseRoll(text, profile)
    check parsed.ok
    let r = evaluate(parsed.val, rng)
    check r.ok
    for one in r.val:
      check one.total in lo..hi

test "audit fixes: one lookup from command to rules":
  check profileOf("/vroll") == (true, prHomebrew)
  check profileOf("/nraw") == (true, prBook)
  check profileOf("/roll") == (true, prNone)
  check not profileOf("/nope")[0]
