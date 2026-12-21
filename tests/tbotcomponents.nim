import std/[json, strutils, tables, unicode, unittest]
import nimdice
import ../apps/nimbot/[components, emojis]

proc fullIds(): Table[string, string] =
  ## Every emoji with an 18-digit id, as long as real ones.
  for f in allFaces():
    for s in DieState: result[emojiName(f.key, s)] = "123456789012345678"

proc textChars(n: JsonNode): int =
  if n.kind == JObject:
    if n.hasKey("content"): result += n["content"].getStr.runeLen
    if n.hasKey("components"):
      for c in n["components"]: result += textChars(c)

proc componentCount(n: JsonNode): int =
  if n.kind == JObject and n.hasKey("components"):
    for c in n["components"]: result += 1 + componentCount(c)

let ids = {"d20_17": "111", "d6_6_crit": "222"}.toTable

let msg = Message(accent: acNeutral, command: "/nimroll", blocks: @[
  Block(kind: bkDice, dice: @[
    DieView(face: "d20-17", text: "17", state: dsNeutral),
    DieView(face: "d6-6", text: "6", state: dsPositive)]),
  Block(kind: bkText, markdown: "## Total 23"),
  Block(kind: bkButtons,
        buttons: @[("Roll again", "roll:/nimroll 2d6 adv")])])

test "a result is a container of dice, text and a button":
  let r = parseJson(toResponse(msg, ids))
  check r["type"].getInt == 4
  check r["data"]["flags"].getInt == 32768
  let box = r["data"]["components"][0]
  check box["type"].getInt == 17
  check not box.hasKey("accent_color")
  # the dice line is a heading, so the emojis show large
  check box["components"][0]["type"].getInt == 10
  check box["components"][0]["content"].getStr ==
    "# <:d20_17:111> <:d6_6_crit:222>\n## Total 23"
  let button = box["components"][1]["components"][0]
  check box["components"][1]["type"].getInt == 1
  check button["type"].getInt == 2 and button["style"].getInt == 2
  check button["label"].getStr == "Roll again"
  check button["custom_id"].getStr == "roll:/nimroll 2d6 adv"

test "dice without an emoji show their number, extra dice are counted":
  var m = msg
  m.blocks[0].dice.add DieView(face: "", text: "734", state: dsNeutral)
  m.blocks[0].more = 60
  let line = parseJson(toResponse(m, ids))["data"]["components"][0][
    "components"][0]["content"].getStr.splitLines[0]
  check line == "# <:d20_17:111> <:d6_6_crit:222> `734` +60 more"

test "outcomes colour the accent bar":
  var m = msg
  for (accent, colour) in [(acCrit, 0xA970CB), (acMiss, 0xFF3D3F),
                           (acPass, 0x5D96D6), (acFail, 0xC88352)]:
    m.accent = accent
    check parseJson(toResponse(m, ids))["data"]["components"][0][
      "accent_color"].getInt == colour

test "errors can be shown only to the person who typed them":
  var rng = initRng(1)
  let err = runCommand("/roll 2d", rng)
  check parseJson(toResponse(err, ids, ephemeral = true))["data"][
    "flags"].getInt == 32768 + 64

test "a roll without dice starts with its text":
  var rng = initRng(2)
  let box = parseJson(toResponse(runCommand("/roll 5", rng), ids))["data"][
    "components"][0]
  check box["components"][0]["content"].getStr.startsWith("## Total 5")

test "review focus: big rolls stay within discord's limits":
  var rng = initRng(3)
  for line in ["/roll d6 x100", "/roll 20d20 x100", "/roll 1000d1000kh1"]:
    let r = parseJson(toResponse(runCommand(line, rng), fullIds()))
    check textChars(r["data"]) <= 4000
    check componentCount(r["data"]) <= 40
  let crowded = parseJson(toResponse(runCommand("/roll 20d20 x100", rng),
                                     fullIds()))
  let rows = crowded["data"]["components"][0]["components"]
  check rows[^2]["content"].getStr.startsWith("-# +85 more rolls: ")

test "repeats are rows split by dividers":
  var rng = initRng(5)
  let box = parseJson(toResponse(runCommand("/roll 2d6 x3", rng), ids))[
    "data"]["components"][0]
  var kinds: seq[int]
  for c in box["components"]: kinds.add c["type"].getInt
  check kinds == @[10, 10, 14, 10, 14, 10, 1]
  for i in [1, 3, 5]:
    check box["components"][i]["content"].getStr.startsWith("# ")

test "review focus: odd labels stay valid json":
  var rng = initRng(4)
  let odd = runCommand("/roll 2d6 [the \"big\" one\\ \u{1F3B2}]", rng)
  check parseJson(toResponse(odd, ids))["type"].getInt == 4
