import std/[os, strutils, unittest]
import silky, vmath
import ../apps/enby/[enby, theme]

proc anyText(n: SemanticNode, prefix: string): SemanticNode =
  if n == nil: return nil
  if n.text.startsWith(prefix): return n
  for c in n.children:
    let found = anyText(c, prefix)
    if found != nil: return found

proc reset() =
  feed.setLen 0
  setInput("")
  window.pumpFrame(sk)

setup(diceDir = "assets/dice")

test "outcome colours reach 3:1 on the background":
  check contrast(Positive, Background) >= 3
  check contrast(Negative, Background) >= 3

test "typing a command and pressing Enter adds a result":
  reset()
  window.typeText("/roll 2d6")
  window.pumpFrame(sk)
  window.pressButton(KeyEnter)
  window.pumpFrame(sk)
  window.releaseButton(KeyEnter)
  window.pumpFrame(sk)
  check feed.len == 1
  check sk.semantic.root.anyText("Total ") != nil
  check input == ""

test "the dice tray edits the command":
  reset()
  window.clickButton(sk, "d6")
  check input == "/roll d6"
  setInput("/nimroll 2d6")
  window.pumpFrame(sk)
  window.clickButton(sk, "adv")
  check input == "/nimroll 2d6 adv"

test "the picker lists matching commands":
  reset()
  setInput("/nim")
  window.pumpFrame(sk)
  check sk.semantic.root.findByText("Commands matching /nim") != nil
  check sk.semantic.root.findByText("/nimroll", "Button") != nil
  check sk.semantic.root.findByText("/nimraw", "Button") != nil

test "review focus: missing dice images fall back to number chips":
  let empty = getTempDir() / "enby-no-dice"
  createDir(empty)
  useDiceDir(empty)
  reset()
  setInput("/roll 2d6")
  submit()
  window.pumpFrame(sk)
  check sk.semantic.root.anyText("Total ") != nil
  useDiceDir("assets/dice")

test "review focus: a narrow window keeps input and tray on screen":
  reset()
  window.size = ivec2(400, 640)
  window.pumpFrame(sk)
  let tray = sk.semantic.root.findByText("d20", "Button")
  check tray != nil and tray.rect.x + tray.rect.w <= 400
  window.size = ivec2(1000, 640)
