import std/unittest
import nimdice/syntax

test "every spelling matches its kind":
  for sp in ModSpellings:
    let (ok, kind, n) = matchMod(sp.text & "3", 0)
    check ok and kind == sp.kind and n == sp.text.len

test "every word matches its kind":
  for sp in WordSpellings:
    let (ok, kind, n) = matchWord(sp.text, 0)
    check ok and kind == sp.kind and n == sp.text.len

test "longest spelling wins":
  check matchMod("kl2", 0) == (true, mkKeepLow, 2)
  check matchMod("ec", 0) == (true, mkCompound, 2)
  check matchMod("rr2", 0) == (true, mkRerollAll, 2)
  check matchMod("!!", 0) == (true, mkCompound, 2)
  check matchMod("4d6kh1", 3) == (true, mkKeep, 2)

test "no match":
  check matchMod("z", 0)[0] == false
  check matchMod("", 0)[0] == false
  check matchWord("adventure", 0) == (true, wkAdv, 3)  # caller checks word end

test "taught forms":
  check taught(mkKeep) == "k"
  check taught(mkCompound) == "ec"
  check taught(mkSuccess) == "s"
  check taught(wkVicious) == "vic"

test "help lines cover every kind":
  check HelpLines.len == ModKind.high.ord + 1 + WordKind.high.ord + 1

test "the macro rejects bad tables at compile time":
  check not compiles(genMatcher(m1, ModKind, @[("a", 0), ("a", 1)]))
  check not compiles(genMatcher(m2, ModKind, newSeq[(string, int)]()))
