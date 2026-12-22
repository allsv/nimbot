import std/[base64, json, strutils, tables, unittest]
import nimdice
import pixie
import ../tools/[emoji, icon, register]

test "every command is registered with one required dice option":
  let cmds = parseJson(commandsPayload())
  check cmds.len == Commands.len
  for c in cmds:
    check c["type"].getInt == 1
    check c["description"].getStr.len in 1..100
    let option = c["options"][0]
    check option["name"].getStr == "dice"
    check option["type"].getInt == 3
    check option["required"].getBool
    check option["description"].getStr.len in 1..100

test "an emoji upload carries the png as a data url":
  let body = parseJson(emojiBody("d6_6", "\x89PNG"))
  check body["name"].getStr == "d6_6"
  check body["image"].getStr == "data:image/png;base64," & encode("\x89PNG")

test "the id module lists emojis by name":
  let src = idsModule(@[("d6_2", "9"), ("d6_1", "8")])
  check "\"d6_1\": \"8\"" in src and "\"d6_2\": \"9\"" in src
  check src.find("d6_1") < src.find("d6_2")

test "an image fingerprint is stable":
  check fnv1a("") == "cbf29ce484222325"
  check fnv1a("a") == "af63dc4c8601ec8c"

test "the upload record reads back":
  let sums = {"d6_2": "bb", "d6_1": "aa"}.toTable
  check sumsText(sums) == "d6_1 aa\nd6_2 bb\n"
  check parseSums(sumsText(sums)) == sums

test "only emojis whose image changed are replaced":
  let local = {"d6_1": "aa", "d6_2": "new", "d6_3": "cc"}.toTable
  let recorded = {"d6_1": "aa", "d6_2": "old"}.toTable
  check not isStale("d6_1", local, recorded)  # same image
  check isStale("d6_2", local, recorded)      # changed image
  check not isStale("d6_3", local, recorded)  # no record: taken as current

test "commands install on servers and accounts":
  let cmds = parseJson(commandsPayload())
  for c in cmds:
    check c["integration_types"].to(seq[int]) == @[0, 1]
    check c["contexts"].to(seq[int]) == @[0, 1, 2]
    # no autocomplete: Discord would call the Worker on every keystroke
    check not c["options"][0].hasKey("autocomplete")

test "registering for everyone clears a test server's own copies":
  check registerRoutes("1", "") ==
    @[("/applications/1/commands", commandsPayload())]
  check registerRoutes("1", "9") ==
    @[("/applications/1/commands", commandsPayload()),
      ("/applications/1/guilds/9/commands", "[]")]

test "the exe icon holds every size as png":
  let ico = icoFile(newImage(64, 64), [16, 32, 48, 256])
  check ico[0 ..< 6] == "\0\0\1\0\4\0"  # reserved, type icon, 4 images
  check ico[6] == '\16'          # first entry: 16 x 16
  check ico[6 + 16 * 3] == '\0'  # 256 is written as 0
  check ico.count("\x89PNG") == 4
