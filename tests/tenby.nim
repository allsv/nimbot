import std/[os, strutils, unittest]
import pixie, silky, silky/textboxes, vmath
from silky/widgets import frameStates
import nimdice/commands
import ../apps/enby/[assets, enby, theme]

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

# enby carries its own fonts and images, so it must start from any folder.
let emptyDir = getTempDir() / "enby-empty-cwd"
createDir(emptyDir)
setCurrentDir(emptyDir)
setup()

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

test "review focus: dice without an image show their number":
  rollOnce("/roll d1000000")  # only faces 1 to 99 have an image
  let shown = dieTexts()
  check shown.len == 1 and shown[0].allCharsInSet(Digits)

test "review focus: a narrow window keeps input and tray on screen":
  reset()
  setInput("/nimroll ")  # the tray shows Nimble words for Nimble commands
  window.size = ivec2(400, 640)
  window.pumpFrame(sk)
  for label in ["d20", "vic", "homebrew"]:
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

proc press(key: Button) =
  window.pressButton(key)
  window.pumpFrame(sk)
  window.releaseButton(key)
  window.pumpFrame(sk)

test "the picker answers the keyboard like Discord's":
  reset()
  window.typeText("/r")  # /roll first, then /nimroll /vroll /nroll ...
  window.pumpFrame(sk)
  press(KeyDown)
  press(KeyEnter)  # picks the highlighted command, sends nothing
  check feed.len == 0 and input == "/nimroll "
  reset()
  window.size = ivec2(1000, 900)  # tall enough to list all six
  window.typeText("/r")
  window.pumpFrame(sk)
  press(KeyUp)  # wraps to the last match
  press(KeyTab)
  check input == "/nraw "
  window.size = ivec2(1000, 640)
  reset()
  window.typeText("/r")
  window.pumpFrame(sk)
  press(KeyEscape)
  check sk.semantic.root.anyText("Commands matching") == nil
  window.typeText("o")  # typing again reopens it
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  check sk.semantic.root.anyText("Commands matching") != nil

test "the tray offers Nimble words only for Nimble commands":
  reset()
  setInput("/roll 2d6")
  window.pumpFrame(sk)
  check sk.semantic.root.findByText("adv", "Button") == nil
  setInput("/nimroll 2d6")
  window.pumpFrame(sk)
  check sk.semantic.root.findByText("adv", "Button") != nil

proc boxText(): string =
  for id, state in textBoxStates:
    if id.endsWith("input"): return state.getText()

test "the message box never shows a scrollbar":
  for line in ["", "/r", "/roll 2d6+3", "/nimroll 4d6 adv"]:
    reset()
    setInput(line)
    window.pumpFrame(sk)
    for id, state in textBoxStates:
      if id.endsWith("input"):
        check state.innerHeight <= state.boxSize.y  # silky's overflow test

test "Up in an empty box brings back earlier commands, as in Discord":
  reset()
  for line in ["/roll 2d6", "/nimroll 3d6"]:
    setInput(line)
    submit()
    window.pumpFrame(sk)
  press(KeyUp)
  check input == "/nimroll 3d6"
  press(KeyUp)
  check input == "/roll 2d6"
  press(KeyDown)
  check input == "/nimroll 3d6"
  press(KeyDown)
  check input == ""

test "a chosen command frames its dice argument, as in Discord":
  reset()
  window.typeText("/roll 2d")
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  check sk.semantic.root.findByText(DiceOption, "Option") != nil
  check boxText() == "2d" and input == "/roll 2d"
  window.typeText("6")
  window.pumpFrame(sk)
  check input == "/roll 2d6"
  setInput("/roll ")
  window.pumpFrame(sk)
  press(KeyBackspace)  # on an empty argument, drops the frame
  check input == "/roll" and boxText() == "/roll"
  check sk.semantic.root.findByText(DiceOption, "Option") == nil
  setInput("/nope 2d6")  # no such command, no frame
  window.pumpFrame(sk)
  check sk.semantic.root.findByText(DiceOption, "Option") == nil

test "the mouse lights up what it is over":
  reset()
  let tile = sk.semantic.root.findByText("d6", "Button")
  window.moveMouse(int(tile.rect.x + 4), int(tile.rect.y + 4))
  window.pumpFrame(sk)
  window.pumpFrame(sk)
  check sk.semantic.root.findByText("d6", "Button").state.hovered

test "the feed never scrolls sideways":
  rollOnce("/roll 2d20+3")
  proc message(n: SemanticNode): SemanticNode =
    if n == nil or n.kind == "Message": return n
    for c in n.children:
      result = message(c)
      if result != nil: return
  let m = message(sk.semantic.root)
  for id, state in frameStates:
    check state.contentSize.x <= m.rect.w

test "text edges are firmed up, as Chromium does for Discord":
  let b = newAtlasBuilder(512, 2)
  b.addFont(parseTtf(RegularFont), "T", 16, AsciiGlyphs)
  let before = b.atlasImage.copy()
  sharpenText(b)
  var (lower, raised) = (0, 0)
  for i in 0 ..< before.data.len:
    if b.atlasImage.data[i].a < before.data[i].a: inc lower
    if b.atlasImage.data[i].a > before.data[i].a: inc raised
  check lower == 0 and raised > 0
