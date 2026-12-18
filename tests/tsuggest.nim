import std/[sequtils, unittest]
import ../apps/enby/[suggest, tray]

test "command picker":
  check suggest("/nim").mapIt(it.title) == @["/nimroll", "/nimraw"]
  check suggest("/nim")[0].insert == "/nimroll "
  check suggest("/zzz").len == 0
  check suggest("").len == 0

test "word and letter suggestions":
  check suggest("/nimroll 2d6+3 a").mapIt(it.title) ==
    @["adv", "adv2", "adv3", "atk"]
  check suggest("/nimroll 2d6+3 a")[1].insert == "/nimroll 2d6+3 adv2"
  check suggest("/roll 2d6 a").len == 0
  check suggest("/roll 4d6k").mapIt(it.title) == @["k", "kl"]
  check suggest("/roll 4d6k")[1].insert == "/roll 4d6kl"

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
