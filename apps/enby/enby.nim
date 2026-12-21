## enby: a Discord-style playground that runs nimbot's commands locally.

import std/[os, sets, strutils, times]
import pixie, silky
import nimdice, nimdice/osseed
import markdown, suggest, theme, tray

const
  DiceSize = 44
  ShapeSize = 30
  TraySides = [4, 6, 8, 10, 12, 20]
  TrayWords = ["adv", "dis", "vic"]
  Profiles = [("roll", "roll"), ("nimroll", "homebrew"), ("nimraw", "book")]
  ExtraGlyphs = @["·", "★", "✖", "…"]
  # Fixed heights so the feed takes exactly what the input area leaves.
  Pad = 12.0'f32
  Gap = 10.0'f32
  HeaderH = 40.0'f32
  InputH = 48.0'f32
  TileH = 48.0'f32
  RowH = 48.0'f32
  PickerChrome = 42.0'f32
  NarrowW = 720.0'f32
  # Avatar, accent bar and card padding beside a message's dice.
  CardChrome = 150.0'f32

var
  window*: Window
  sk*: Silky
  feed*: seq[Message]
  input*: string
  rng: Rng
  baked: HashSet[string]
  pending: string  # a "Roll again" line to run after this frame
  follow: int      # frames left to pin the feed to its end
  stamps: seq[(string, string)]  # each result's typed line and time
  rulesOpen: bool
  winW: float32    # window width; sk.size is the current box inside ui:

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

proc post(line: string) =
  feed.add runCommand(line, rng)
  stamps.setLen feed.len - 1
  stamps.add (line.strip, now().format("'Today at' HH:mm"))
  follow = 2  # the new result's size is only known a frame later

proc submit*() =
  if input.strip.len > 0:
    post(input)
    setInput("")

func tintFor(s: DieState): ColorRGBX =
  case s
  of dsPositive: Positive
  of dsNegative: Negative
  of dsDropped: Dropped
  of dsNeutral: Text

func cardFor(a: Accent): string =
  case a
  of acCrit: "card.crit"
  of acMiss: "card.miss"
  of acPass: "card.pass"
  of acFail: "card.fail"
  of acNeutral: "card.neutral"

func isTagLine(spans: seq[markdown.Span]): bool =
  spans.len > 0 and (spans[0].text.startsWith("★") or
    spans[0].text.startsWith("✖") or spans[0].text.startsWith("PASS") or
    spans[0].text.startsWith("FAIL"))

proc drawTags(id, line: string) =
  ## Outcome labels as pills: icon, word and colour all carry the outcome.
  let tags = line.split("  ")
  for k, tag in tags:
    var icon = ""
    var word = tag
    var colour: ColorRGBX = Text
    if tag.startsWith("★ ") or tag.startsWith("✖ "):
      icon = if tag.startsWith("★"): "star" else: "skull"
      word = tag[4 .. ^1]
    if tag.startsWith("★"): colour = theme.Positive
    if tag.startsWith("✖"): colour = Negative
    if tag == "PASS": colour = Pass
    if tag == "FAIL": colour = Fail
    group id & " tag " & $k:
      layout LeftToRight
      itemSpacing 4
      horizontalPadding 7
      verticalPadding 3
      hug()
      patch "round4.9patch", 4
      tint TagBg
      if icon.len > 0:
        rectangle id & " tag icon " & $k:
          size 14, 14
          image "icons/" & icon, colour
      text id & " tag text " & $k:
        font "SmallBold"
        tint colour
        characters word

proc drawSpans(id: string, style: LineStyle, spans: seq[markdown.Span]) =
  group id:
    layout LeftToRight
    itemSpacing 0
    hug()
    for j, sp in spans:
      let face = case style
        of lsHeader: "Total"
        of lsSubtext: (if sp.bold: "SmallBold" else: "Small")
        of lsCode: "Code"
        else:
          if sp.bold: "Bold" elif sp.italic: "Italic" else: "Default"
      let colour =
        if sp.strike: Muted
        elif style == lsSubtext and not sp.bold: Muted
        else: Text
      text id & " " & $j:
        font face
        tint colour
        characters sp.text
        if sp.strike:
          rectangle id & " strike " & $j:
            height 1
            fillWidth()
            centerY()
            tint Muted

proc drawText(bid, md: string) =
  let lines = parseBlock(md)
  var l = 0
  while l < lines.len:
    let (style, spans) = lines[l]
    if style == lsHeader and l + 1 < lines.len and isTagLine(lines[l + 1][1]):
      group bid & " head " & $l:
        layout LeftToRight
        itemSpacing 10
        hug()
        drawSpans(bid & " line " & $l, style, spans)
        var tags = ""
        for sp in lines[l + 1][1]: tags.add sp.text
        group bid & " tags " & $l:
          layout LeftToRight
          itemSpacing 6
          verticalPadding 7
          hug()
          drawTags(bid & " t" & $l, tags)
      l += 2
    else:
      drawSpans(bid & " line " & $l, style, spans)
      inc l

proc perRow(): int =
  ## Dice that fit beside the avatar; silky has no wrapping layout.
  max(1, int((winW - CardChrome) / (DiceSize + 6)))

proc rowWidth(m: Message): float32 =
  ## The widest dice row or text line, for dividers in a card that hugs
  ## its content.
  result = 120
  for blk in m.blocks:
    case blk.kind
    of bkDice:
      result = max(result, float32(min(blk.dice.len, perRow())) *
                           (DiceSize + 6))
    of bkText:
      for line in blk.markdown.splitLines:
        result = max(result, sk.getTextSize("Default", line).x)
    else: discard

proc drawDice(bid: string, blk: Block) =
  let perRow = perRow()
  var row = 0
  while row * perRow < blk.dice.len:
    group bid & " row " & $row:
      layout LeftToRight
      itemSpacing 6
      hug()
      for k in row * perRow ..< min(blk.dice.len, (row + 1) * perRow):
        let d = blk.dice[k]
        rectangle bid & " die " & $k:
          size DiceSize, DiceSize
          semanticKind "Die"
          semanticText d.text
          if d.face in baked:
            image "dice/" & d.face, tintFor(d.state)
          else:
            patch "round6.9patch", 6
            tint Field
            text bid & " chip " & $k:
              font "Bold"
              tint tintFor(d.state)
              center()
              characters d.text
    inc row
  if blk.more > 0:
    text bid & " more":
      font "Small"
      tint Muted
      characters "+" & $blk.more & " more"

proc drawMessage(i: int, m: Message) =
  let id = "msg " & $i
  let (line, time) = if i < stamps.len: stamps[i] else: (m.command, "")
  group id:
    layout LeftToRight
    itemSpacing 14
    hug()
    rectangle id & " avatar":
      size 40, 40
      semanticKind "Avatar"
      image "brand/nimbot-avatar"
    group id & " body":
      layout TopToBottom
      itemSpacing 4
      hug()
      group id & " who":
        layout LeftToRight
        itemSpacing 8
        hug()
        text id & " name":
          font "Bold"
          characters "nimbot"
        text id & " time":
          font "Small"
          tint Muted
          verticalPadding 2
          characters time
      group id & " used":
        layout LeftToRight
        itemSpacing 4
        hug()
        text id & " used word":
          font "Small"
          tint Muted
          characters "used"
        group id & " used pill":
          horizontalPadding 4
          verticalPadding 1
          hug()
          patch "round4.9patch", 4
          tint CodeBg
          text id & " used line":
            font "Code"
            characters line
      group id & " card":
        layout TopToBottom
        itemSpacing 6
        horizontalPadding 16
        verticalPadding 12
        hug()
        patch cardFor(m.accent) & ".9patch", 8
        for b, blk in m.blocks:
          let bid = id & " block " & $b
          case blk.kind
          of bkDice: drawDice(bid, blk)
          of bkText: drawText(bid, blk.markdown)
          of bkSeparator:
            rectangle bid:
              semanticKind "Divider"
              size rowWidth(m), 1
              tint DividerC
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
  let commands = ' ' notin input
  group "picker":
    layout TopToBottom
    itemSpacing 2
    fillWidth()
    hugHeight()
    horizontalPadding 8
    verticalPadding 8
    patch "round8.9patch", 8
    tint PickerBg
    text "picker title":
      font "SmallBold"
      tint Muted
      characters (if commands: "Commands matching " & input else: "Options")
    for k, s in options:
      group "pick " & $k:
        layout LeftToRight
        itemSpacing 12
        horizontalPadding 8
        verticalPadding 6
        fillWidth()
        height RowH - 2
        patch "round6.9patch", 6
        tint (if k == 0: RowHi else: PickerBg)
        semanticKind "Button"
        semanticText s.title
        onClick: setInput(s.insert)
        if commands:
          rectangle "pick avatar " & $k:
            size 28, 28
            image "brand/nimbot-avatar-small"
        group "pick words " & $k:
          layout TopToBottom
          itemSpacing 0
          hug()
          text "pick title " & $k:
            font "Bold"
            characters s.title
          text "pick desc " & $k:
            font "Small"
            tint Muted
            characters s.desc
        if commands:
          # Push "nimbot" to the right edge; fill would take its space too.
          let used = 28 + max(sk.getTextSize("Bold", s.title).x,
                              sk.getTextSize("Small", s.desc).x) +
                     sk.getTextSize("Small", "nimbot").x + 3 * 12
          rectangle "pick gap " & $k:
            width max(0'f32, winW - 32 - 16 - 16 - used)
            height 1
        if commands:
          text "pick bot " & $k:
            font "Small"
            tint Muted
            characters "nimbot"

template pill(id, label: string, on: bool, arrow: bool, action: untyped) =
  group id:
    layout LeftToRight
    itemSpacing 4
    horizontalPadding 12
    verticalPadding 5
    # Clicks need a known size, so pills are measured instead of hugged.
    size sk.getTextSize("Default", label).x + 24 + (if arrow: 14 else: 0), 30
    patch "round12.9patch", 12
    tint (if on: PillOn else: Field)
    semanticKind "Button"
    semanticText label
    onClick: action
    text id & " text":
      tint (if on: theme.Positive else: Text)
      characters label
    if arrow:
      rectangle id & " arrow":
        size 10, 20
        image "droparrow", Muted

proc divider(id: string) =
  rectangle id:
    size 1, 28
    tint DividerC

proc currentRules(): string =
  let profile = profileOf(input.strip.split(' ')[0])[1]
  for (name, label) in Profiles:
    if profileOf("/" & name)[1] == profile: return label

proc drawTrayDice() =
  group "tray dice":
    layout LeftToRight
    itemSpacing 8
    hug()
    for s in TraySides:
      let label = "d" & $s
      group "tile " & label:
        size TileH, TileH
        patch "round6.9patch", 6
        tint Field
        semanticKind "Button"
        semanticText label
        onClick: setInput(addDie(input, s))
        if ("shape-d" & $s) in baked:
          rectangle "tile shape " & label:
            size ShapeSize, ShapeSize
            center()
            image "shape/d" & $s, Text
        else:
          text "tile text " & label:
            center()
            characters label

proc drawTrayRules() =
  group "tray rules":
    layout LeftToRight
    itemSpacing 8
    hug()
    let words = strutils.splitWhitespace(input)
    for w in TrayWords:
      pill("word " & w, w, w in words, false):
        setInput(toggleWord(input, w))
    divider "tray split rules"
    if rulesOpen:
      for (name, label) in Profiles:
        pill("rules " & label, label, label == currentRules(), false):
          setInput(setCommand(input, name))
          rulesOpen = false
    else:
      pill("rules", currentRules(), false, true):
        rulesOpen = true

proc drawTray(narrow: bool) =
  group "tray":
    layout (if narrow: TopToBottom else: LeftToRight)
    itemSpacing 10
    fillWidth()
    hugHeight()
    horizontalPadding 10
    verticalPadding 8
    patch "round8.9patch", 8
    tint Surface
    drawTrayDice()
    if not narrow: divider "tray split dice"
    drawTrayRules()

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
  winW = sk.size.x
  let narrow = winW < NarrowW
  let trayH = (if narrow: 2 * TileH + 10 else: TileH) + 16
  let pickerH =
    if options.len == 0: 0'f32
    else: options.len.float32 * RowH + PickerChrome + Gap
  let feedH = max(60'f32, sk.size.y - Pad - HeaderH - InputH - trayH -
                  pickerH - 3 * Gap - Pad)
  ui:
    group "root":
      box 0, 0, sk.size.x, sk.size.y
      patch "bg.9patch", 0
      tint rgbx(255, 255, 255, 255)
      layout TopToBottom
      itemSpacing Gap
      horizontalPadding 16
      verticalPadding Pad
      group "header":
        layout TopToBottom
        itemSpacing 10
        fillWidth()
        height HeaderH - Gap
        group "header row":
          layout LeftToRight
          itemSpacing 10
          hug()
          text "header name":
            font "Bold"
            characters "# table-rolls"
          text "header sub":
            font "Small"
            tint Muted
            verticalPadding 2
            characters "enby · bot preview"
        rectangle "header rule":
          height 1
          fillWidth()
          tint DividerC
      group "feed":
        layout TopToBottom
        itemSpacing 18
        verticalPadding 8
        fillWidth()
        height feedH
        scrollable()
        for i, m in feed: drawMessage(i, m)
      drawPicker(options)
      group "input box":
        layout LeftToRight
        itemSpacing 10
        horizontalPadding 14
        verticalPadding 10
        fillWidth()
        height InputH
        patch "round8.9patch", 8
        tint Field
        text "input plus":
          font "Total"
          tint Muted
          verticalPadding -6
          characters "+"
        textInput "input", input
      drawTray(narrow)
  if enter: submit()
  if pending.len > 0:
    post(pending)
    pending = ""
  sk.endUi()
  if follow > 0:
    # Like Discord, a new result scrolls into view.
    for id, state in frameStates:
      if id.endsWith("feed"):
        state.scrollPos.y = max(0'f32, state.contentSize.y - feedH)
    dec follow
    sk.requestFrame()
  focusInput()
  window.swapBuffers()

proc rounded(radius: int, colour = rgbx(255, 255, 255, 255),
             patch = radius): Image =
  ## A rounded box for 9-patches; white ones are tinted per use.
  let side = max(radius, patch) * 2 + 2
  result = newImage(side, side)
  let ctx = newContext(result)
  ctx.fillStyle = colour.color
  ctx.fillRoundedRect(rect(0, 0, side.float32, side.float32), radius.float32)

proc card(accent: ColorRGBX): Image =
  ## The result card: a coloured strip on the left, like Discord's embeds.
  result = newImage(20, 20)
  let ctx = newContext(result)
  ctx.fillStyle = accent.color
  ctx.fillRoundedRect(rect(0, 0, 20, 20), 6)
  ctx.fillStyle = CardBg.color
  ctx.fillRoundedRect(rect(4, 0, 16, 20), 0, 6, 6, 0)

proc arrowDown(): Image =
  result = newImage(10, 20)
  let ctx = newContext(result)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  let p = newPath()
  p.moveTo(1, 8); p.lineTo(9, 8); p.lineTo(5, 13); p.closePath()
  ctx.fill(p)

proc gradient(): Image =
  result = newImage(2, 256)
  for y in 0 ..< 256:
    let t = y.float32 / 255
    let c = mix(Background.color, BackgroundLow.color, t * t)
    for x in 0 ..< 2: result[x, y] = c.rgbx

proc round(img: Image, size: int): Image =
  ## Cuts an avatar into a circle.
  result = img.resize(size, size)
  let mask = newImage(size, size)
  let ctx = newContext(mask)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  ctx.fillCircle(circle(vec2(size / 2, size / 2), size / 2))
  result.draw(mask, blendMode = MaskBlend)

proc setup*(diceDir = "assets/dice") =
  ## Builds the atlas, opens the window and seeds the roller.
  let builder = newAtlasBuilder(2048, 4)
  for f in walkFiles(diceDir / "*.png"):
    discard builder.addImage("dice/" & f.splitFile.name,
                             readImage(f).resize(DiceSize, DiceSize))
  let avatar = readImage("assets/brand/nimbot-avatar.png")
  discard builder.addImage("brand/nimbot-avatar", avatar.round(40))
  discard builder.addImage("brand/nimbot-avatar-small", avatar.round(28))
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
      ("textbox", rgbx(0, 0, 0, 0), 6), ("textbox.disabled", Surface, 6),
      ("textbox.error", Negative, 6), ("scrollbar", Neutral, 4),
      ("scrollbar.track", Surface, 4), ("header", Surface, 6),
      ("header.hover", Field, 6), ("header.dragging", Field, 6),
      ("dropdown", Field, 6), ("textbox.focus", rgbx(0, 0, 0, 0), 6), ("tooltip", Surface, 6), ("window", Surface, 14)]:
    discard builder.addImage(key & ".9patch", rounded(min(patch, 6), colour, patch))
  for r in [4, 6, 8, 12]:
    discard builder.addImage("round" & $r & ".9patch", rounded(r))
  for (key, accent) in [("neutral", Neutral), ("crit", Positive),
                        ("miss", Negative), ("pass", Pass), ("fail", Fail)]:
    discard builder.addImage("card." & key & ".9patch", card(accent))
  discard builder.addImage("bg.9patch", gradient())
  discard builder.addImage("droparrow", arrowDown())
  let glyphs = AsciiGlyphs & ExtraGlyphs
  builder.addFont("assets/fonts/NotoSans-Regular.ttf", "Default", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Bold.ttf", "Bold", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Italic.ttf", "Italic", 15, glyphs)
  builder.addFont("assets/fonts/NotoSans-Bold.ttf", "Total", 24, glyphs)
  builder.addFont("assets/fonts/NotoSans-Regular.ttf", "Small", 12, glyphs)
  builder.addFont("assets/fonts/NotoSans-Bold.ttf", "SmallBold", 12, glyphs)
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
