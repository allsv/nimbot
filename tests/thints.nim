import std/[sequtils, strutils, unicode, unittest]
import nimdice

test "an empty field offers example rolls":
  check hints("", prNone).mapIt(it.value) ==
    @["2d6+3", "d20+5 vs 15", "4d6dl x6", "d%"]
  check hints("", prHomebrew).mapIt(it.value) ==
    @["2d6 adv", "atk 2d6 vic", "d20+4 vs 12", "d8 dis"]
  for e in hints("", prHomebrew): check parseRoll(e.value, prHomebrew).ok
  for e in hints("", prNone): check parseRoll(e.value, prNone).ok

test "typed text comes first, with its error when it does not parse":
  check hints("2d6+3", prNone)[0] == Hint(name: "2d6+3", value: "2d6+3")
  let bad = hints("2d", prNone)[0]
  check bad.value == "2d"
  check bad.name == "2d · expected a number of sides after 'd'"

test "letters being typed are completed":
  check "2d6 adv" in hints("2d6 a", prHomebrew).mapIt(it.value)
  # half a word is not an error worth showing while it can be completed
  check hints("2d6 a", prHomebrew)[0].value == "2d6 adv"
  check "2d6 adv" notin hints("2d6 a", prNone).mapIt(it.value)
  check "4d6dl" in hints("4d6d", prNone).mapIt(it.value)
  check hints("2d6 a", prHomebrew).len <= 25
  let c = completions("2d6+3 a", prHomebrew)
  check c.mapIt(it.word) == @["adv", "adv2", "adv3", "atk"]
  check c[1].text == "2d6+3 adv2" and c[1].desc == "double advantage"

test "review focus: every choice fits Discord's 100 characters":
  for text in ["1+".repeat(60) & "1", "2d6 [" & "é".repeat(60) & "]",
               "d" & "9".repeat(120), "2d6 [" & "x".repeat(90) & "] a"]:
    for h in hints(text, prHomebrew):
      check h.name.runeLen in 1..100 and h.value.runeLen in 1..100
