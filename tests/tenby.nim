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

setup(diceDir = "assets/dice", emojiDir = "bin/emoji")

proc dieTexts(): seq[string] =
  proc walk(n: SemanticNode, found: var seq[string]) =
    if n == nil: return
    if n.kind == "Die": found.add n.text
    for c in n.children: walk(c, found)
  walk(sk.semantic.root, result)

proc rollOnce(line: string) =
  reset()
  setInput(line)
  submit()
  window.pumpFrame(sk)
  window.pumpFrame(sk)

test "outcome colours reach 3:1 on the background":
  check contrast(Positive, Background) >= 3
  check contrast(Negative, Background) >= 3
  check contrast(Pass, Background) >= 3
  check contrast(Fail, Background) >= 3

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
  window.clickButton(sk, "/nimraw")
  check input.startsWith("/nimraw")

test "review focus: missing dice images fall back to number chips":
  let empty = getTempDir() / "enby-no-dice"
  createDir(empty)
  useEmojiDir(empty)
  reset()
  setInput("/roll d1")
  submit()
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  check sk.semantic.root.anyText("Total ") != nil
  check dieTexts() == @["1"]
  useEmojiDir("bin/emoji")

test "review focus: a narrow window keeps input and tray on screen":
  reset()
  window.size = ivec2(400, 640)
  window.pumpFrame(sk)
  for label in ["d20", "vic", "roll"]:
    let b = sk.semantic.root.findByText(label, "Button")
    check b != nil and b.rect.x + b.rect.w <= 400
  window.size = ivec2(1000, 640)

test "skins for silky widgets are in the atlas":
  for key in ["button.9patch", "button.hover.9patch", "button.down.9patch",
              "frame.9patch", "textbox.9patch", "scrollbar.9patch",
              "scrollbar.track.9patch"]:
    check key in sk.atlas.entries

test "the feed follows new results":
  reset()
  for i in 1..6:
    setInput("/roll d6")
    submit()
    window.pumpFrame(sk)
  window.pumpFrame(sk)
  let feedNode = sk.semantic.root.findByName("feed")
  var last: SemanticNode
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.text.startsWith("Total "): last = n
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  check last != nil and feedNode != nil
  check last.rect.y + last.rect.h <= feedNode.rect.y + feedNode.rect.h + 1

test "the dice row wraps inside the window":
  reset()
  setInput("/roll 40d6")
  submit()
  window.pumpFrame(sk)
  var widest = 0'f32
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.kind == "Image": widest = max(widest, n.rect.x + n.rect.w)
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  check widest <= 1000

test "a result's avatar, dice and text never overlap":
  reset()
  setInput("/roll 2d6")
  submit()
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  var parts: seq[SemanticNode]
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.kind in ["Die", "Avatar"] or n.text.startsWith("Total ") or
        n.text == "nimbot":
      parts.add n
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  var dice: seq[SemanticNode]
  for p in parts:
    if p.kind == "Die": dice.add p
  check dice.len == 2
  check dice[0].rect.y == dice[1].rect.y
  for i in 0 ..< parts.len:
    for j in i + 1 ..< parts.len:
      let (a, b) = (parts[i].rect, parts[j].rect)
      let apart = a.x + a.w <= b.x or b.x + b.w <= a.x or
                  a.y + a.h <= b.y or b.y + b.h <= a.y
      if not apart: echo "overlap: ", parts[i].kind, " ", parts[i].text,
                         " / ", parts[j].kind, " ", parts[j].text
      check apart

test "the rules pill switches between roll, homebrew and book":
  reset()
  setInput("/roll 2d6")
  window.pumpFrame(sk)
  window.clickButton(sk, "roll")
  window.pumpFrame(sk)
  window.clickButton(sk, "book")
  check input == "/nimraw 2d6"

test "repeats are rows with a visible divider between them":
  reset()
  setInput("/roll 2d6 x3")
  submit()
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  var dividers, dice: seq[SemanticNode]
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.kind == "Divider": dividers.add n
    if n.kind == "Die": dice.add n
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  check dice.len == 6 and dividers.len == 2
  for k, d in dividers:
    # wide enough to see, and between the rows it separates
    check d.rect.w >= 80 and d.rect.h >= 1
    check d.rect.y > dice[2 * k].rect.y and d.rect.y < dice[2 * k + 2].rect.y

test "dice are the emoji images Discord shows":
  rollOnce("/roll d1")  # a d1 always shows its top face: lilac
  check dieTexts() == @["d12_1_crit"]

test "outcome lines are plain text, as in Discord":
  rollOnce("/nimraw d1 nocrit")  # a book d1 that cannot crit always misses
  check sk.semantic.root.anyText(" MISS") != nil
  # Noto Sans has no ✖ or ★, so they are drawn as images in the line
  var symbols: seq[string]
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.kind == "Symbol": symbols.add n.text
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  check symbols == @["✖"]

test "the header reads like Discord's":
  rollOnce("/nimraw d1 nocrit")
  let used = sk.semantic.root.anyText("you used")
  let command = sk.semantic.root.anyText("/nimraw")
  let name = sk.semantic.root.anyText("nimbot")
  check used != nil and command != nil and name != nil
  check used.rect.y < name.rect.y and command.rect.x > used.rect.x
  check sk.semantic.root.anyText("APP") != nil
  check sk.semantic.root.anyText("Today at") == nil  # Discord shows 19:14

test "a chosen command shows its option, as Discord does":
  reset()
  setInput("/roll ")
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  check sk.semantic.root.anyText("Dice to roll, like 2d6+3") != nil

test "tray tiles show their die shapes":
  rollOnce("/roll d6")
  var shapes = 0
  proc walk(n: SemanticNode) =
    if n == nil: return
    if n.kind == "Shape": inc shapes
    for c in n.children: walk(c)
  walk(sk.semantic.root)
  check shapes == 6

test "review focus: the command picker never pushes the input off the window":
  for (w, h) in [(400, 640), (1000, 500), (1000, 640)]:
    reset()
    window.size = ivec2(w.int32, h.int32)
    setInput("/")  # every command matches
    window.pumpFrame(sk)
    window.pumpFrame(sk)
    for label in ["d20", "roll"]:
      let b = sk.semantic.root.findByText(label, "Button")
      check b != nil
      if b != nil: check b.rect.y + b.rect.h <= h.float32 - 8
  window.size = ivec2(1000, 640)
  setInput("")
