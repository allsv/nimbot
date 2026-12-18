## enby: a Discord-style playground that runs nimbot's commands locally.

import std/[os, sets, strutils]
import pixie, silky
import nimdice, nimdice/osseed
import markdown, suggest, theme, tray

const
  DiceSize = 44
  ShapeSize = 26
  TraySides = [4, 6, 8, 10, 12, 20]
  TrayWords = ["adv", "dis", "vic"]
  Profiles = [("roll", "roll"), ("nimroll", "homebrew"), ("nimraw", "book")]
  ExtraGlyphs = @["·", "★", "✖"]
  # Fixed heights so the feed takes exactly what the input area leaves.
  Pad = 12.0'f32
  Gap = 8.0'f32
  HeaderH = 30.0'f32
  InputH = 40.0'f32
  TrayH = 92.0'f32
  # Avatar, accent bar and card padding beside a message's dice.
  CardChrome = 140.0'f32
  RowH = 37.0'f32

var
  window*: Window
  sk*: Silky
  feed*: seq[Message]
  input*: string
  rng: Rng
  baked: HashSet[string]
  pending: string  # a "Roll again" line to run after this frame
  follow: bool     # scroll the feed to its end on the next frame

proc useDiceDir*(dir: string) =
  ## Which faces have images; the others show as number chips.
  baked.clear()
  if dirExists(dir):
    for f in walkFiles(dir / "*.png"):
      baked.incl f.splitFile.name

proc setInput*(line: string) =
  ## Replaces the command line; the text box keeps its own copy too.
  input = line
  for id, state in textBoxStates:
    if id.endsWith("input"): state.setText(line)

proc submit*() =
  if input.strip.len > 0:
    feed.add runCommand(input, rng)
    follow = true
    setInput("")

func tintFor(s: DieState): ColorRGBX =
  case s
  of dsPositive: Positive
  of dsNegative: Negative
  of dsDropped: Dropped
  of dsNeutral: Text

func accentFor(a: Accent): ColorRGBX =
  case a
  of acPositive: Positive
  of acNegative: Negative
  of acNeutral: Neutral

proc drawSpans(id: string, style: LineStyle, spans: seq[markdown.Span]) =
  group id:
    layout LeftToRight
    hug()
    for j, sp in spans:
      var words = sp.text
      var mark = ""
      if j == 0 and words.startsWith("★ "): (mark, words) = ("star", words[4 .. ^1])
      if j == 0 and words.startsWith("✖ "): (mark, words) = ("skull", words[4 .. ^1])
      if mark.len > 0: image "icons/" & mark, Text
      let face = case style
        of lsHeader: "Header"
        of lsSubtext: "Small"
        of lsCode: "Code"
        else:
          if sp.bold: "Bold" elif sp.italic: "Italic" else: "Default"
      let colour = if style == lsSubtext or sp.strike: Muted else: Text
      text id & " " & $j:
        font face
        tint colour
        characters words
        if sp.strike:
          rectangle id & " strike " & $j:
            height 1
            fillWidth()
            centerY()
            tint Muted

proc drawMessage(i: int, m: Message) =
  let id = "msg " & $i
  group id:
    layout LeftToRight
    itemSpacing 12
    hug()
    image "brand/nimbot-avatar"
    group id & " body":
      layout TopToBottom
      itemSpacing 4
      hug()
      text id & " name":
        font "Bold"
        characters "nimbot"
      text id & " used":
        font "Small"
        tint Muted
        characters "used " & m.command
      group id & " card":
        layout LeftToRight
        hug()
        rectangle id & " bar":
          width 4
          fillHeight()
          tint accentFor(m.accent)
        group id & " content":
          layout TopToBottom
          itemSpacing 6
          horizontalPadding 12
          verticalPadding 8
          hug()
          for b, blk in m.blocks:
            let bid = id & " block " & $b
            case blk.kind
            of bkDice:
              # silky has no wrapping layout, so rows are cut by width.
              let perRow = max(1, int((sk.size.x - CardChrome) / (DiceSize + 4)))
              var row = 0
              while row * perRow < blk.dice.len:
                group bid & " row " & $row:
                  layout LeftToRight
                  itemSpacing 4
                  hug()
                  for k in row * perRow ..< min(blk.dice.len, (row + 1) * perRow):
                    let d = blk.dice[k]
                    if d.face in baked:
                      image "dice/" & d.face, tintFor(d.state)
                    else:
                      text bid & " chip " & $k:
                        font "Bold"
                        tint tintFor(d.state)
                        characters d.text
                inc row
              if blk.more > 0:
                text bid & " more":
                  font "Small"
                  tint Muted
                  characters "+" & $blk.more & " more"
            of bkText:
              for l, (style, spans) in parseBlock(blk.markdown):
                drawSpans(bid & " line " & $l, style, spans)
            of bkButtons:
              group bid:
                layout LeftToRight
                hug()
                for (label, customId) in blk.buttons:
                  button label:
                    if customId.startsWith("roll:"):
                      pending = customId["roll:".len .. ^1]

proc drawPicker(options: seq[Suggestion]) =
  if options.len == 0: return
  group "picker":
    layout TopToBottom
    fillWidth()
    hugHeight()
    horizontalPadding 8
    verticalPadding 6
    if ' ' notin input:
      text "picker title":
        font "Small"
        tint Muted
        characters "Commands matching " & input
    for s in options:
      button s.title:
        setInput(s.insert)

proc drawTray() =
  group "tray":
    layout TopToBottom
    itemSpacing 6
    fillWidth()
    hugHeight()
    horizontalPadding 8
    verticalPadding 6
    group "tray dice":
      layout LeftToRight
      itemSpacing 6
      hug()
      for s in TraySides:
        button "d" & $s:
          setInput(addDie(input, s))
    group "tray rules":
      layout LeftToRight
      itemSpacing 6
      hug()
      for w in TrayWords:
        button w:
          setInput(toggleWord(input, w))
      for (name, label) in Profiles:
        button label:
          setInput(setCommand(input, name))

proc focusInput() =
  # The command line keeps the keyboard, as Discord's message box does.
  for id, state in textBoxStates:
    if id.endsWith("input") and not state.focused:
      state.focus(sk, window, id)

proc frame*() =
  ## One UI frame; also driven by the tests.
  sk.beginUi(window, window.size)
  sk.clearScreen(Background)
  let enter = window.buttonPressed[KeyEnter]
  let options = suggest(input)
  let pickerH =
    if options.len == 0: 0'f32
    else: (options.len + (if ' ' notin input: 1 else: 0)).float32 * RowH + Gap
  let feedH = max(60'f32, sk.size.y - 2 * Pad - HeaderH - InputH - TrayH -
                  pickerH - 4 * Gap)
  ui:
    frame "root":
      box 0, 0, sk.size.x, sk.size.y
      layout TopToBottom
      itemSpacing Gap
      horizontalPadding 16
      verticalPadding Pad
      text "header":
        font "Bold"
        characters "# table-rolls"
      group "feed":
        layout TopToBottom
        itemSpacing 14
        fillWidth()
        height feedH
        scrollable()
        for i, m in feed: drawMessage(i, m)
      drawPicker(options)
      textInput "input", input
      drawTray()
  if enter: submit()
  if pending.len > 0:
    feed.add runCommand(pending, rng)
    pending = ""
    follow = true
  sk.endUi()
  if follow:
    # Like Discord, a new result scrolls into view.
    for id, state in frameStates:
      if id.endsWith("feed"):
        state.scrollPos.y = max(0'f32, state.contentSize.y - feedH)
        follow = false
  focusInput()
  window.swapBuffers()

proc skin(colour: ColorRGBX, patch: int): Image =
  ## A rounded box for silky's 9-patch widget frames.
  let side = patch * 2 + 2
  result = newImage(side, side)
  let ctx = newContext(result)
  ctx.fillStyle = colour.color
  ctx.fillRoundedRect(rect(0, 0, side.float32, side.float32), (patch - 2).float32)

proc setup*(diceDir = "assets/dice") =
  ## Builds the atlas, opens the window and seeds the roller.
  let builder = newAtlasBuilder(2048, 4)
  for f in walkFiles(diceDir / "*.png"):
    discard builder.addImage("dice/" & f.splitFile.name,
                             readImage(f).resize(DiceSize, DiceSize))
  for (key, size) in [("nimbot-avatar", 40), ("enby-app-icon", 32)]:
    discard builder.addImage("brand/" & key,
      readImage("assets/brand" / key & ".png").resize(size, size))
  for name in ["star", "skull"]:
    discard builder.addImage("icons/" & name,
      readImage("assets/icons" / name & ".png").resize(14, 14))
  for s in TraySides:
    let f = diceDir / "shape-d" & $s & ".png"
    if fileExists(f):
      discard builder.addImage("shape/d" & $s,
                               readImage(f).resize(ShapeSize, ShapeSize))
  for (key, colour, patch) in [
      ("button", Neutral, 8), ("button.hover", Hover, 8),
      ("button.down", Field, 8), ("button.disabled", Surface, 8),
      ("button.error", Negative, 8), ("frame", Background, 6),
      ("textbox", Field, 6), ("textbox.disabled", Surface, 6),
      ("textbox.error", Negative, 6), ("scrollbar", Neutral, 4),
      ("scrollbar.track", Surface, 4), ("header", Surface, 6),
      ("header.hover", Field, 6), ("header.dragging", Field, 6),
      ("dropdown", Field, 6), ("tooltip", Surface, 6), ("window", Surface, 14)]:
    discard builder.addImage(key & ".9patch", skin(colour, patch))
  let glyphs = AsciiGlyphs & ExtraGlyphs
  builder.addFont("assets/fonts/NotoSans-Regular.ttf", "Default", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Bold.ttf", "Bold", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Italic.ttf", "Italic", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Bold.ttf", "Header", 22, glyphs)
  builder.addFont("assets/fonts/NotoSans-Regular.ttf", "Small", 12, glyphs)
  builder.addFont("assets/fonts/NotoSans-Regular.ttf", "Code", 13, glyphs)
  let atlasPath = getTempDir() / "enby-atlas.png"
  builder.write(atlasPath)
  window = newWindow("enby", ivec2(1000, 640))
  when not defined(silkyTesting):
    window.icon = readImage("assets/brand/enby-app-icon.png").resize(64, 64)
  makeContextCurrent(window)
  loadExtensions()
  sk = newSilky(window, atlasPath)
  sk.theme.defaultTextColor = Text
  useDiceDir(diceDir)
  rng = initRng(osSeed())
  window.onFrame = frame

when isMainModule:
  setup()
  while not window.closeRequested:
    pollEvents()
