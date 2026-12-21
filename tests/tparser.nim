import std/[strutils, unittest]
import nimdice/[ast, parser, syntax]

proc ok(s: string, p = prNone): Roll =
  let r = parseRoll(s, p)
  check r.ok
  if r.ok: result = r.val

proc bad(s: string, p = prNone): DiceError =
  let r = parseRoll(s, p)
  check not r.ok
  if not r.ok: result = r.err

test "round trip to taught spelling":
  check $ok("2d20kh1") == "2d20k1"
  check $ok("2d20kh") == "2d20k"
  check $ok("3d6!") == "3d6e"
  check $ok("10d10>=8") == "10d10s8"
  check $ok("4d6 dl") == "4d6dl"
  check $ok("2D6 + 3") == "2d6 + 3"
  check $ok("d20+5 vs 15") == "d20 + 5 vs 15"
  check $ok("4d6dl x6") == "4d6dl x6"
  check $ok("2d6+3 adv vic", prHomebrew) == "2d6 + 3 adv vic"
  check $ok("(1+2)*3") == "(1 + 2) * 3"
  check $ok("-d6") == "-d6"
  check $ok("4dF") == "4dF"
  check $ok("d%") == "d%"

test "die kinds":
  check ok("d%").expr.die == dkPercent
  check ok("d100").expr.die == dkPercent
  check ok("4dF").expr.die == dkFudge
  check ok("d3").expr.die == dkHalf
  check ok("d5").expr.die == dkHalf
  check ok("d66").expr.die == dkDigits
  check ok("d7").expr.die == dkStd

test "precedence":
  let e = ok("1+2*3").expr
  check e.kind == nkAdd and e.rhs.kind == nkMul

test "labels":
  check ok("2d6[fire]+3").expr.lhs.label == "fire"
  check ok("2d6+3 [fire]").label == "fire"
  check bad("d6[" & "x".repeat(101) & "]").msg ==
    "labels are at most 100 characters"
  check bad("d6[fire").msg == "labels end with ']'"

test "limits":
  check bad("1001d6").msg == "at most 1000 dice in one term"
  check bad("d1000001").msg == "at most 1000000 sides"
  check bad("d6 x101").msg == "at most 100 repeats"
  check bad("0d6").msg == "roll at least one die"
  check bad("d0").msg == "a die needs at least one side"

test "modifier rules":
  check bad("4d6k4").msg == "keep fewer dice than you roll"
  check bad("4d6dl4").msg == "drop fewer dice than you roll"
  check bad("4d6f1").msg == "'f' needs an 's' before it"
  check bad("4d6kk").msg == "'k' appears twice"
  check bad("4dFe").msg == "letters do not work on dF, d44, d66 or d88"
  check bad("10d10s").msg == "'s' needs a number, like s8"

test "errors point at the character":
  check bad("2d6+").pos == 4
  check bad("2d").msg == "expected a number of sides after 'd'"
  check bad("2d").pos == 2
  check bad("2d6 adv").msg == "'adv' only works in /nimroll and /nimraw"
  check bad("d6ro").msg ==
    "use 'r' to reroll once or 'rr' to reroll until above"
  check bad("d6 + ").msg == "expected a number, a die or '('"
  check bad("(d6").msg == "missing ')'"
  check bad("d6 z").msg == "unexpected 'z'"

test "review focus: case, spaces, letter runs":
  check $ok(" 4D6DL ") == "4d6dl"
  check $ok("2d20 K") == "2d20k"
  check $ok("4d6klE") == "4d6kle"
  check ok("2d6rr2").expr.mods[0].kind == mkRerollAll

test "words":
  let r = ok("atk d20+35 dis2", prBook)
  check r.words == {wkAttack, wkDis} and r.dis == 2
  check r.profile == prBook

suite "review fixes":
  test "numbers are 64-bit on every target":
    check typeof(Node(kind: nkNum).num) is int64
    check typeof(Roll().target) is int64

  test "nesting and operator limits":
    check bad("(".repeat(51) & "1" & ")".repeat(51)).msg ==
      "at most 50 nested levels"
    check bad("-".repeat(51) & "1").msg == "at most 50 nested levels"
    check bad("1" & "+1".repeat(201)).msg == "at most 200 operators per roll"
    check ok("(".repeat(50) & "1" & ")".repeat(50)).expr.kind == nkNum

  test "labels after a space belong to the dice before them":
    let r = ok("2d6 [fire] + 1d4 [cold]")
    check r.expr.lhs.label == "fire" and r.expr.rhs.label == "cold"
    check ok("2d6+3 [fire]").label == "fire"

  test "errors quote whole characters":
    check bad("2d6 × 2").msg == "unexpected '×'"

test "advantage glued to a die belongs to that die":
  let r = ok("1d20 + 1d6adv", prHomebrew)
  check r.expr.rhs.adv == 1
  check r.words == {}
  check $r == "d20 + d6adv"
  check bad("d6adv").msg == "'adv' only works in /nimroll and /nimraw"
  check bad("2d6eadv", prHomebrew).msg == "'adv' needs plain dice like 2d6"

test "several words glued to a die":
  let r = ok("2d6advvic", prHomebrew)
  check r.expr.adv == 1 and r.words == {wkVicious}
  check $r == "2d6adv vic"
  check ok("2d6vicadv", prHomebrew).expr.adv == 1
  let both = ok("1d20adv2dis", prHomebrew).expr
  check both.adv == 2 and both.dis == 1

test "audit fixes: rolls that never stop are typos":
  check bad("d6e1").msg == "'e' would never stop; use e2 or more"
  check bad("d6e1").pos == 2
  check bad("d1e").msg == "'e' would never stop; use e2 or more"
  check bad("d6!!1").msg == "'ec' would never stop; use ec2 or more"
  check bad("d6rr6").msg == "'rr' would never stop on a d6; use rr5 or less"
  check bad("d6rr6").pos == 2
  check bad("d1rr").msg == "'rr' would never stop on a d1; use rr0 or less"
  discard ok("d6e2")
  discard ok("d6rr5")
  discard ok("d%rr99")

test "advantage takes any level":
  let r = ok("d20 adv5", prHomebrew)
  check r.adv == 5 and $r == "d20 adv5"
  check ok("2d6adv4", prHomebrew).expr.adv == 4
  check $ok("2d6adv4", prHomebrew) == "2d6adv4"
  check ok("d20 adv dis3", prBook).dis == 3
  check bad("d20 adv0", prHomebrew).msg == "advantage levels go from 1 to 1000"
  check bad("d20 adv1001", prHomebrew).msg == "advantage levels go from 1 to 1000"
  check bad("d20 adv5", prNone).msg == "'adv' only works in /nimroll and /nimraw"
