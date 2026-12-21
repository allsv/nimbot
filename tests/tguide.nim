## The user guide stays within its size, and every roll in it parses.

import std/[sequtils, strutils, unicode, unittest]
import nimdice

const
  Guide = "docs/user-guide.md"
  Refused = ["d6e1", "d6rr6"]  # shown in the guide as rolls nimbot refuses

proc inlineCode(text: string): seq[string] =
  ## Every `code` span outside fenced blocks.
  var fenced = false
  for line in text.splitLines:
    if line.startsWith("```"):
      fenced = not fenced
      continue
    if fenced: continue
    let parts = line.split('`')
    for i in countup(1, parts.high, 2): result.add parts[i]

proc isSpelling(code: string): bool =
  ## A bare letter or word from the tables, like `kl` or `adv2`.
  code[0] in Letters and code.len <= 6 and
    code.allCharsInSet(Letters + Digits) and code[1 .. ^1].anyIt(it in Letters)

test "the guide fits its size limit":
  check readFile(Guide).runeLen <= 60_000

test "every roll in the guide parses":
  var checked = 0
  for code in inlineCode(readFile(Guide)):
    var profile = prNone
    var notation = code
    if code.startsWith("/"):
      let space = code.find(' ')
      if space < 0: continue  # a command name on its own
      let (known, p) = profileOf(code[0 ..< space])
      if not known: continue
      (profile, notation) = (p, code[space + 1 .. ^1])
    elif code[0] notin Digits + {'d', '('} or code.isSpelling or
        code in Refused:
      continue
    var parsed = parseRoll(notation, profile)
    # Nimble words appear in rolls written without their command
    if not parsed.ok and profile == prNone:
      parsed = parseRoll(notation, prHomebrew)
    if not parsed.ok: echo "does not parse: ", code, " (", parsed.err.msg, ")"
    check parsed.ok
    inc checked
  check checked >= 30
