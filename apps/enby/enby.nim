## enby: a Discord-style playground that runs nimbot's commands locally.

import std/[math, os, sets, strutils, times, unicode]
import pixie, silky
import nimdice, nimdice/osseed
import assets, markdown, suggest, theme, tray
import ../nimbot/emojis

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
  RowH = 60.0'f32       # a command in the picker
  PickerChrome = 42.0'f32
  MinFeedH = 60.0'f32
  NarrowW = 720.0'f32
  # Avatar, accent bar and card padding beside a message's dice.
  CardChrome = 150.0'f32
  AccentW = 5.0'f32  # Discord's accent strip, measured at 100% zoom
  Symbols = ["★", "✖"]
  SymbolSize = 13.0'f32

var
  window*: Window
  sk*: Silky
  feed*: seq[Message]
  input*: string
  rng: Rng
  baked: HashSet[string]
  shapes: set[0..20]  # tray tiles whose die shape is loaded
  pending: string  # a "Roll again" line to run after this frame
  follow: int      # frames left to pin the feed to its end
  stamps: seq[string]  # each result's time
  pick: int          # the highlighted command in the picker
  closedAt: string   # the input when Esc closed the picker
  lastInput: string
  box: string        # the text box: the line, or its argument once framed
  history: seq[string]  # sent commands, for Up in an empty box
  back: int          # how far Up has gone back in the history
  rulesOpen: bool
  winW: float32    # window width; sk.size is the current box inside ui:


proc commandOf(line: string): string =
  ## The chosen command, once a known one is followed by a space.
  let i = line.find(' ')
  if line.startsWith("/") and i > 0 and profileOf(line[0 ..< i])[0]:
    result = line[0 ..< i]

proc setInput*(line: string) =
  ## Replaces the command line. Once a command is chosen the text box holds
  ## only its argument, framed as Discord frames an option.
  input = line
  let cmd = commandOf(line)
  box = if cmd.len > 0: line[cmd.len + 1 .. ^1] else: line
  for id, state in textBoxStates:
    if id.endsWith("input"): state.setText(box)

proc post(line: string) =
  feed.add runCommand(line, rng)
  stamps.setLen feed.len - 1
  stamps.add now().format("HH:mm")
  follow = 2  # the new result's size is only known a frame later

proc submit*() =
  if input.strip.len > 0:
    post(input)
    history.add input
    back = 0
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

func symbolParts(text: string): seq[string] =
  ## `text` split so each outcome symbol is a part of its own.
  for r in text.runes:
    let c = $r
    if c in Symbols: result.add c
    elif result.len > 0 and result[^1] notin Symbols: result[^1].add c
    else: result.add c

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
      for k, part in symbolParts(sp.text):
        let pid = id & " " & $j & " " & $k
        if part in Symbols:
          rectangle pid:  # Noto Sans has no ★ or ✖
            size SymbolSize, SymbolSize
            centerY()
            semanticKind "Symbol"
            semanticText part
            image (if part == "★": "glyph/star" else: "glyph/cross"), colour
        else:
          text pid:
            font face
            tint colour
            characters part
            if sp.strike:
              rectangle pid & " strike":
                height 1
                fillWidth()
                centerY()
                tint Muted

proc drawText(bid, md: string) =
  for l, (style, spans) in parseBlock(md):
    drawSpans(bid & " line " & $l, style, spans)
    if style == lsHeader:
      rectangle bid & " after " & $l:  # Discord's space below a heading
        size 1, 4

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
        let name = emojiName(d.face, d.state)
        rectangle bid & " die " & $k:
          size DiceSize, DiceSize
          semanticKind "Die"
          if d.face.len > 0 and name in baked:
            semanticText name  # what Discord reads aloud for the emoji
            image "emoji/" & name
          else:
            semanticText d.text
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
  let time = if i < stamps.len: stamps[i] else: ""
  group id:
    layout TopToBottom
    itemSpacing 2
    fillWidth()  # Discord lights the whole row under the mouse
    hugHeight()
    verticalPadding 9  # the gap between messages, inside the lit row
    patch "round4.9patch", 4
    tint rgbx(0, 0, 0, 0)
    semanticKind "Message"
    # Discord's reply line: who used which command, above the bot's name.
    group id & " used":
      layout LeftToRight
      itemSpacing 4
      hug()
      rectangle id & " used indent":
        size 19, 1
      rectangle id & " connector":  # from the avatar up to the reply line
        size 34, 12
        image "connector"
      text id & " used line":
        font "Small"
        characters "you used"
      text id & " used command":
        font "Small"
        tint LinkBlue
        characters m.command
    group id & " row":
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
          itemSpacing 6
          hug()
          text id & " name":
            font "Bold"
            characters "nimbot"
          group id & " app":
            horizontalPadding 4
            verticalPadding 1
            hug()
            patch "round4.9patch", 4
            tint AppBadge
            text id & " app text":
              font "SmallBold"
              tint rgbx(255, 255, 255, 255)
              characters "APP"
          text id & " time":
            font "Small"
            tint Muted
            verticalPadding 2
            characters time
        group id & " card":
          layout TopToBottom
          itemSpacing 6
          # Discord insets text 16 px past its accent strip.
          horizontalPadding AccentW + 16
          verticalPadding 16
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
    # Discord lights a message under the mouse. A plain rectangle test, after
    # the children so the height is known: silky gives the hover to the
    # scrolling feed around it.
    if sk.mousePos.overlaps(sk.scopeRect()) and
        sk.mousePos.overlaps(sk.clipRect):
      tint MessageHover

proc optionBar(): bool =
  ## A known command and a space: Discord names the option being typed.
  ' ' in input and profileOf(input.strip(trailing = false).split(' ')[0])[0]

proc drawPicker(options: seq[Suggestion]) =
  if options.len == 0 and not optionBar(): return
  let commands = options.len > 0
  group "picker":
    layout TopToBottom
    itemSpacing 2
    fillWidth()
    hugHeight()
    horizontalPadding 8
    verticalPadding 8
    patch "round8.9patch", 8
    tint PickerBg
    if commands:
      text "picker title":
        font "SmallBold"
        tint Muted
        characters "Commands matching " & input
    else:
      group "picker option":  # Discord's bar naming the option being typed
        layout LeftToRight
        itemSpacing 8
        hug()
        text "picker option name":
          font "Bold"
          characters DiceOption
        text "picker option desc":
          font "Small"
          tint Muted
          characters DiceOptionDesc
    for k, s in options:
      group "pick " & $k:
        layout LeftToRight
        itemSpacing 12
        horizontalPadding 8
        verticalPadding 6
        fillWidth()
        height RowH - 2
        patch "round6.9patch", 6
        tint (if k == pick: RowHi else: PickerBg)
        onHover: tint RowHi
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
          group "pick head " & $k:
            layout LeftToRight
            itemSpacing 6
            hug()
            text "pick title " & $k:
              font "Bold"
              characters s.title
            if commands and k == pick:
              group "pick chip " & $k:  # the option Discord shows on the pick
                horizontalPadding 6
                verticalPadding 1
                hug()
                patch "round4.9patch", 4
                tint ChipBg
                text "pick chip text " & $k:
                  font "Small"
                  characters DiceOption
          if s.desc.len > 0:
            text "pick desc " & $k:
              font "Small"
              tint Muted
              characters s.desc
        if commands:
          # Push "nimbot" to the right edge; fill would take its space too.
          let chip = if k == pick: sk.getTextSize("Small", DiceOption).x + 18
                     else: 0'f32
          let used = 28 + max(sk.getTextSize("Bold", s.title).x + chip,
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
    onHover: tint (if on: PillOn else: FieldHover)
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
        onHover: tint FieldHover
        semanticKind "Button"
        semanticText label
        onClick: setInput(addDie(input, s))
        if s in shapes:
          rectangle "tile shape " & label:
            semanticKind "Shape"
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
    # /roll knows no Nimble words, so the tray does not offer them there.
    if profileOf(input.strip.split(' ')[0])[1] != prNone:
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
  # Up in an empty box brings back earlier commands, as Discord's does.
  if back > 0 and input != history[^back]: back = 0
  var recalled = false
  if input == "" or back > 0:
    if window.buttonPressed[KeyUp] and back < history.len:
      inc back
      recalled = true
    elif window.buttonPressed[KeyDown] and back > 0:
      dec back
      recalled = true
    if recalled: setInput(if back > 0: history[^back] else: "")
  if input != lastInput:
    (pick, lastInput) = (0, input)
  let matches = if input == closedAt: @[] else: suggest(input)
  winW = sk.size.x
  let narrow = winW < NarrowW
  let trayH = (if narrow: 2 * TileH + 10 else: TileH) + 16
  # Only the commands that fit above a minimal feed, so the input and the
  # tray stay on screen in a short or narrow window.
  let room = sk.size.y - Pad - HeaderH - InputH - trayH - 3 * Gap - Pad -
             MinFeedH - PickerChrome - Gap
  let options = matches[0 ..< clamp(int(room / RowH), 0, matches.len)]
  # The picker answers the keyboard as Discord's does.
  var picked = false
  if options.len > 0 and not recalled:
    let n = options.len
    if window.buttonPressed[KeyDown]: pick = (pick + 1) mod n
    if window.buttonPressed[KeyUp]: pick = (pick + n - 1) mod n
    pick = min(pick, n - 1)
    if enter or window.buttonPressed[KeyTab]:
      setInput(options[pick].insert)
      lastInput = input
      picked = true
    elif window.buttonPressed[KeyEscape]:
      closedAt = input
  let pickerH =
    if options.len > 0: options.len.float32 * RowH + PickerChrome + Gap
    elif optionBar(): PickerChrome + Gap
    else: 0'f32
  let feedH = max(MinFeedH, sk.size.y - Pad - HeaderH - InputH - trayH -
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
        # No item spacing: silky adds it to the content's width too, which
        # makes full-width messages overflow sideways. Messages pad instead.
        itemSpacing 0
        fillWidth()
        height feedH
        scrollable()
        for i, m in feed: drawMessage(i, m)
      drawPicker(options)
      group "input box":
        layout LeftToRight
        itemSpacing 10
        horizontalPadding 14
        # silky's box is a line plus padding, and rounding can leave the line
        # a hair taller than the box, which shows a scrollbar; round it up.
        let pad = sk.theme.padding.float32
        let boxH = ceil(sk.atlas.fonts["Default"].lineHeight) + pad * 2
        verticalPadding (InputH - boxH) / 2
        fillWidth()
        height InputH
        patch "round8.9patch", 8
        tint Field
        text "input plus":
          font "Total"
          tint Muted
          verticalPadding -6
          characters "+"
        let cmd = commandOf(input)
        let wasEmpty = box.len == 0
        if cmd.len > 0:
          group "input command":
            size sk.getTextSize("Default", cmd).x, boxH
            verticalPadding pad  # level with the text in the box
            text "input command text":
              characters cmd
          let nameW = sk.getTextSize("Default", DiceOption).x + 16
          # Discord's frame grows with the argument; the slack keeps the
          # character typed this frame inside it.
          let boxW = min(sk.getTextSize("Default", box).x + pad * 2 + 24,
                         sk.size.x - nameW - pad * 3)
          group "input option":
            layout LeftToRight
            size nameW + boxW, boxH
            patch "option.9patch", 6
            semanticKind "Option"
            semanticText DiceOption
            group "input option name":
              size nameW, boxH
              horizontalPadding 8
              verticalPadding pad
              patch "optionname.9patch", 6
              tint ChipBg
              text "input option name text":
                tint Muted
                characters DiceOption
            sk.textBox(window, "input", box, boxW, boxH,
                       wrapWords = false, singleLine = true)
          input = cmd & " " & box
          if wasEmpty and box.len == 0 and window.buttonPressed[KeyBackspace]:
            setInput(cmd)  # Backspace on an empty argument drops the frame
        else:
          sk.textBox(window, "input", box, sk.size.x - pad * 3, boxH,
                     wrapWords = false, singleLine = true)
          input = box
          if commandOf(input).len > 0: setInput(input)  # frame it
        if recalled:
          let state = textBoxStates["input"]
          state.cursor = state.runes.len  # at the end, as Discord puts it
          state.selector = state.cursor
      drawTray(narrow)
  if enter and not picked: submit()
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

proc sharpenText*(builder: AtlasBuilder) =
  ## Light text blended onto a dark background in sRGB looks thin and soft,
  ## as the edge pixels come out darker than their coverage. A coverage
  ## gamma, as Chromium applies to text, firms the edges up.
  const Gamma = 1.45
  var curve: array[256, uint8]
  for i in 0 .. 255: curve[i] = uint8(round(pow(i / 255, 1 / Gamma) * 255))
  for font in builder.atlas.fonts.values:
    for variants in font.entries.values:
      for e in variants:
        for y in e.y ..< e.y + int(ceil(e.boundsHeight * font.pixelScale)):
          for x in e.x ..< e.x + int(ceil(e.boundsWidth * font.pixelScale)):
            let c = builder.atlasImage[x, y]  # white, premultiplied
            builder.atlasImage[x, y] =
              rgbx(curve[c.r], curve[c.g], curve[c.b], curve[c.a])

proc outline(radius: int, border, fill: ColorRGBX): Image =
  ## A rounded box with a 1 px border, for Discord's option frame.
  let side = radius * 2 + 2
  result = newImage(side, side)
  let ctx = newContext(result)
  ctx.fillStyle = border.color
  ctx.fillRoundedRect(rect(0, 0, side.float32, side.float32), radius.float32)
  ctx.fillStyle = fill.color
  ctx.fillRoundedRect(rect(1, 1, side.float32 - 2, side.float32 - 2),
                      radius.float32 - 1)

proc leftRounded(radius: int): Image =
  ## White, rounded on the left only: the option name inside its frame.
  let side = radius * 2 + 2
  result = newImage(side, side)
  let ctx = newContext(result)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  ctx.fillRoundedRect(rect(1, 1, side.float32 - 1, side.float32 - 2),
                      radius.float32 - 1, 0, 0, radius.float32 - 1)

proc card(accent: ColorRGBX): Image =
  ## The result card: a coloured strip on the left, like Discord's embeds.
  result = newImage(20, 20)
  let ctx = newContext(result)
  ctx.fillStyle = accent.color
  ctx.fillRoundedRect(rect(0, 0, 20, 20), 6)
  ctx.fillStyle = CardBg.color
  ctx.fillRoundedRect(rect(AccentW, 0, 20 - AccentW, 20), 0, 6, 6, 0)

proc star(): Image =
  ## ★ in white, tinted per use.
  result = newImage(32, 32)
  let ctx = newContext(result)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  ctx.beginPath()
  for i in 0 ..< 10:
    let r = (if i mod 2 == 0: 15.5 else: 6.5)
    let a = PI / 2 + float(i) * PI / 5
    let (x, y) = (16 + r * cos(a), 17 - r * sin(a))
    if i == 0: ctx.moveTo(x, y) else: ctx.lineTo(x, y)
  ctx.closePath()
  ctx.fill()

proc cross(): Image =
  ## ✖ in white, tinted per use.
  result = newImage(32, 32)
  let ctx = newContext(result)
  ctx.strokeStyle = rgba(255, 255, 255, 255)
  ctx.lineWidth = 6
  ctx.lineCap = SquareCap
  ctx.beginPath()
  ctx.moveTo(7, 7)
  ctx.lineTo(25, 25)
  ctx.moveTo(25, 7)
  ctx.lineTo(7, 25)
  ctx.stroke()

proc connector(): Image =
  ## Discord's reply line: up from the avatar, then right to the reply.
  result = newImage(34, 12)
  let ctx = newContext(result)
  ctx.strokeStyle = ConnectorC.color
  ctx.lineWidth = 2
  ctx.beginPath()
  ctx.moveTo(1, 12)
  ctx.lineTo(1, 8)
  ctx.quadraticCurveTo(1, 2, 7, 2)
  ctx.lineTo(34, 2)
  ctx.stroke()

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

proc setup*() =
  ## Builds the atlas from the images built into the exe, opens the window
  ## and seeds the roller. Dice are the emoji images the bot uploads.
  let builder = newAtlasBuilder(2048, 4)
  for (name, png) in EmojiPngs:
    discard builder.addImage("emoji/" & name,
                             decodeImage(png).resize(DiceSize, DiceSize))
    baked.incl name
  let avatar = decodeImage(AvatarPng)
  discard builder.addImage("brand/nimbot-avatar", avatar.round(40))
  discard builder.addImage("brand/nimbot-avatar-small", avatar.round(28))
  for (s, png) in ShapePngs:
    discard builder.addImage("shape/d" & $s,
                             decodeImage(png).resize(ShapeSize, ShapeSize))
    shapes.incl s
  for (key, colour, patch) in [
      ("button", ButtonBg, 8), ("button.hover", ButtonHover, 8),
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
  discard builder.addImage("connector", connector())
  discard builder.addImage("option.9patch", outline(6, Neutral, Field))
  discard builder.addImage("optionname.9patch", leftRounded(6))
  discard builder.addImage("glyph/star", star().resize(13, 13))
  discard builder.addImage("glyph/cross", cross().resize(13, 13))
  let glyphs = AsciiGlyphs & ExtraGlyphs
  let (regular, bold) = (parseTtf(RegularFont), parseTtf(BoldFont))
  builder.addFont(regular, "Default", 16, glyphs)
  builder.addFont(bold, "Bold", 16, glyphs)
  builder.addFont(parseTtf(ItalicFont), "Italic", 16, glyphs)
  builder.addFont(bold, "Total", 26, glyphs)
  builder.addFont(regular, "Small", 13, glyphs)
  builder.addFont(bold, "SmallBold", 13, glyphs)
  builder.addFont(regular, "Code", 13, glyphs)
  sharpenText(builder)
  let atlasPath = getTempDir() / "enby-atlas.png"
  builder.write(atlasPath)
  window = newWindow("enby", ivec2(1000, 640))
  when not defined(silkyTesting):
    window.icon = decodeImage(IconPng).resize(64, 64)
  makeContextCurrent(window)
  loadExtensions()
  sk = newSilky(window, atlasPath)
  sk.theme.defaultTextColor = Text
  rng = initRng(osSeed())
  window.onFrame = frame

when isMainModule:
  setup()
  while not window.closeRequested:
    pollEvents()
