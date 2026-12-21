import std/[json, sequtils, strutils, unittest]
import nimdice
import ../apps/nimbot/bot

proc flags(response: string): int =
  parseJson(response)["data"]["flags"].getInt

test "a slash command gets a public result":
  var rng = initRng(42)
  check flags(reply("/nimroll 2d6 adv", rng)) == 32768

test "roll again repeats the command it carries":
  var rng1 = initRng(7)
  var rng2 = initRng(7)
  check reply("roll:/nimroll 2d6 adv", rng2) ==
    reply("/nimroll 2d6 adv", rng1)

test "review focus: bad input is a private error, never a crash":
  var rng = initRng(1)
  for bad in ["", "/roll", "/roll ???", "roll:", "nope", "roll:/nope 2d6"]:
    check flags(reply(bad, rng)) == 32768 + 64

test "a failed check is a result, not an error":
  var rng = initRng(3)
  # too long for a roll again button, so the message has a single block
  let line = "/roll " & "1+".repeat(60) & "1 vs 1000"
  check flags(reply(line, rng)) == 32768

test "autocomplete answers with hints and rolls nothing":
  var rng = initRng(1)
  let before = rng
  let r = parseJson(reply("auto:/nimroll 2d6 a", rng))
  check r["type"].getInt == 8
  check r["data"]["choices"].len in 1..25
  check "2d6 adv" in r["data"]["choices"].mapIt(it["value"].getStr)
  check parseJson(reply("auto:/nimroll ", rng))["data"]["choices"][0][
    "value"].getStr == "2d6 adv"
  check rng == before
  # review focus: unknown commands still get a valid, empty answer
  check parseJson(reply("auto:/nope 2d6", rng))["data"]["choices"].len == 0
