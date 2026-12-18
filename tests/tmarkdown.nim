import std/unittest
import ../apps/enby/markdown

func sp(t: string, b = false, i = false, s = false): Span =
  Span(text: t, bold: b, italic: i, strike: s)

test "line styles":
  check parseLine("## Total 12") == (lsHeader, @[sp("Total 12")])
  check parseLine("-# small")[0] == lsSubtext
  check parseLine("plain")[0] == lsBody

test "inline spans":
  check parseLine("-# [~~1~~, **6**]")[1] ==
    @[sp("["), sp("1", s = true), sp(", "), sp("6", b = true), sp("]")]
  check parseLine("a *b* c")[1] == @[sp("a "), sp("b", i = true), sp(" c")]

test "unclosed markers stay literal":
  check parseLine("**x")[1] == @[sp("**x")]

test "code fences are literal lines":
  let lines = parseBlock("```\n2d6+\n    ^\n```\nexpected")
  check lines[0] == (lsCode, @[sp("2d6+")])
  check lines[1] == (lsCode, @[sp("    ^")])
  check lines[2] == (lsBody, @[sp("expected")])

test "spaced asterisks are operators, escapes are literal":
  check parseLine("2d6 * 2 * 3")[1] == @[sp("2d6 * 2 * 3")]
  check parseLine("\\*\\*hi\\*\\*")[1] == @[sp("**hi**")]
