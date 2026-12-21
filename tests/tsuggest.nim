import std/[sequtils, unittest]
import nimdice
import ../apps/enby/[suggest, tray]

test "command picker matches anywhere in the name, starts first":
  check suggest("/nim").mapIt(it.title) == @["/nimroll", "/nimraw"]
  check suggest("/nim")[0].insert == "/nimroll "
  check suggest("/roll").mapIt(it.title) ==
    @["/roll", "/nimroll", "/vroll", "/nroll"]
  check suggest("/zzz").len == 0
  check suggest("").len == 0

test "after a command the picker shows the bot's autocomplete":
  check suggest("/nimroll ").mapIt(it.title) ==
    hints("", prHomebrew).mapIt(it.name)
  let s = suggest("/nimroll 2d6 a")
  check s.anyIt(it.title == "2d6 adv · advantage" and
                it.insert == "/nimroll 2d6 adv")
  check suggest("/roll 2d").mapIt(it.title)[0] ==
    "2d · expected a number of sides after 'd'"

test "dice tray":
  check addDie("", 6) == "/roll d6"
  check addDie("/roll d6", 6) == "/roll 2d6"
  check addDie("/roll 2d6", 20) == "/roll 2d6 + d20"
  check addDie("/roll d66", 6) == "/roll d66 + d6"
  check addDie("/nimroll 2d6 adv", 6) == "/nimroll 3d6 adv"
  check toggleWord("/nimroll 2d6", "adv") == "/nimroll 2d6 adv"
  check toggleWord("/nimroll 2d6 adv", "adv") == "/nimroll 2d6"
  check setCommand("/roll 2d6", "nimraw") == "/nimraw 2d6"
  check setCommand("", "nimroll") == "/nimroll "
