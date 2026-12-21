import std/[base64, json, os, strutils, unittest]
import nimdice
import ../tools/[emoji, register]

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

test "a discord id tells when it was made":
  # the example from Discord's own snowflake documentation
  check uploadedAt("175928847299117063") == 1462015105796

test "baking again leaves unchanged images alone":
  let path = getTempDir() / "nimbot-ttools.png"
  removeFile(path)
  check writeIfChanged(path, "first")
  check not writeIfChanged(path, "first")
  check writeIfChanged(path, "second")
  check readFile(path) == "second"
  removeFile(path)
