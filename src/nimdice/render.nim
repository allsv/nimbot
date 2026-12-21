## Roll results and errors -> `Message`.

import std/strutils
import ast, dice, faces, message, parser

const
  MaxDiceShown* = 40
  MaxCustomId = 100  # Discord's custom_id limit
  MaxCalcDice = 20   # dice listed per term in the calculation
  MaxMarkdown = 3500 # under Discord's 4000-character text limit
  # Repeats: a row is one text and one divider in Discord, so 15 rows fit
  # its 40 components; the text budgets add up to under MaxMarkdown.
  MaxRollsShown* = 15
  MaxDicePerRow = 10
  RowText = 180
  RestText = 600

func escapeMd(s: string): string =
  ## Typed text shown as-is, not as markdown.
  for c in s:
    if c in {'\\', '*', '_', '~', '`', '|', '>', '#'}: result.add '\\'
    result.add c

func capped(md: string, limit = MaxMarkdown): string =
  ## Cuts long markdown on a character boundary.
  if md.len <= limit: return md
  var i = limit - 1
  while i > 0 and (ord(md[i]) and 0xC0) == 0x80: dec i
  md[0 ..< i] & "…"

func state(d: DieRoll): DieState =
  if dfCrit in d.flags or dfNat20 in d.flags: dsPositive
  elif dfMiss in d.flags or dfNat1 in d.flags: dsNegative
  elif dfDropped in d.flags: dsDropped
  elif dfMax in d.flags: dsPositive
  elif dfMin in d.flags: dsNegative
  else: dsNeutral

func collectDice(t: Trace, views: var seq[DieView], more: var int,
                 limit: int) =
  ## The first `limit` faces; the rest are only counted.
  if t.node.kind == nkDice:
    for d in t.dice:
      if views.len >= limit:
        more += d.faces.len
        continue
      for i, (found, spec) in faceSpecsFor(d, t.node.die):
        if views.len < limit:
          views.add DieView(face: if found: spec.key else: "",
                            text: $d.faces[i], state: d.state)
        else: inc more
  for c in t.children: collectDice(c, views, more, limit)

func dieText(d: DieRoll): string =
  if dfDropped in d.flags: "~~" & $d.value & "~~"
  elif dfCrit in d.flags: "**" & $d.value & "**"
  else: $d.value

func calcText(t: Trace): string

func operand(t: Trace, parent: Node, right = false): string =
  ## Brackets by the same rule as the notation (`$` in parser.nim).
  result = calcText(t)
  if t.node.power < parent.power or
      (right and t.node.power == parent.power):
    result = "(" & result & ")"

func calcText(t: Trace): string =
  case t.node.kind
  of nkNum: $t.node.num
  of nkDice:
    var parts: seq[string]
    for d in t.dice[0 ..< min(t.dice.len, MaxCalcDice)]: parts.add d.dieText
    if t.dice.len > MaxCalcDice:
      parts.add "… +" & $(t.dice.len - MaxCalcDice)
    "[" & parts.join(", ") & "]"
  of nkNeg: "-" & operand(t.children[0], t.node)
  of nkAdd, nkSub, nkMul, nkDiv:
    let op = case t.node.kind
      of nkAdd: " + "
      of nkSub: " - "
      of nkMul: " \\* "
      else: " / "
    operand(t.children[0], t.node) & op &
      operand(t.children[1], t.node, right = true)

func labels(outcomes: set[Outcome]): string =
  var parts: seq[string]
  if ocCrit in outcomes: parts.add "★ CRIT"
  if ocNat20 in outcomes: parts.add "★ NAT 20"
  if ocMiss in outcomes: parts.add "✖ MISS"
  if ocNat1 in outcomes: parts.add "✖ NAT 1"
  if ocPass in outcomes: parts.add "PASS"
  if ocFail in outcomes: parts.add "FAIL"
  parts.join("  ")

func accentOf(outcomes: set[Outcome]): Accent =
  ## Crits and misses outrank passes and fails; bad outranks good.
  if outcomes * {ocMiss, ocNat1, ocBottom} != {}: acMiss
  elif outcomes * {ocCrit, ocNat20, ocTop} != {}: acCrit
  elif ocFail in outcomes: acFail
  elif ocPass in outcomes: acPass
  else: acNeutral

func addDice(blocks: var seq[Block], t: Trace, limit: int) =
  var views: seq[DieView]
  var more = 0
  collectDice(t, views, more, limit)
  if views.len > 0: blocks.add Block(kind: bkDice, dice: views, more: more)

func renderRoll*(command: string, roll: Roll,
                 results: seq[RollResult]): Message =
  ## Dice, total and calculation, then "Roll again". Repeats get a row each
  ## (dice, then total and calculation) with dividers between.
  result = Message(command: command)
  var all: set[Outcome]
  let notation = escapeMd($roll)
  if results.len == 1:
    let r = results[0]
    all = r.outcomes
    result.blocks.addDice(r.trace, MaxDiceShown)
    var md = "## Total " & $r.total
    let tags = labels(r.outcomes)
    if tags.len > 0: md.add "\n" & tags
    md.add "\n-# " & notation & " · " & calcText(r.trace)
    result.blocks.add Block(kind: bkText, markdown: capped(md))
  else:
    result.blocks.add Block(kind: bkText,
                            markdown: capped("-# " & notation, RowText))
    for i, r in results:
      all.incl r.outcomes
      if i >= MaxRollsShown: continue
      if i > 0: result.blocks.add Block(kind: bkSeparator)
      result.blocks.addDice(r.trace, MaxDicePerRow)
      var md = "**Total " & $r.total & "**"
      let tags = labels(r.outcomes)
      if tags.len > 0: md.add "  " & tags
      md.add " · " & calcText(r.trace)
      result.blocks.add Block(kind: bkText, markdown: capped(md, RowText))
    if results.len > MaxRollsShown:
      var rest: seq[string]
      for r in results[MaxRollsShown .. ^1]: rest.add $r.total
      let md = "-# +" & $rest.len & " more rolls: " & rest.join(", ")
      result.blocks.add Block(kind: bkText, markdown: capped(md, RestText))
  result.accent = accentOf(all)
  let again = "roll:" & command & " " & $roll
  if again.len <= MaxCustomId:
    result.blocks.add Block(kind: bkButtons,
                            buttons: @[("Roll again", again)])

func renderError*(command, input: string, err: DiceError): Message =
  ## The input with a marker under the offending character, then the error.
  # A fence inside the input would end the code block early.
  let safe = input.replace("```", "``\u200B`")
  let md = "```\n" & safe & "\n" & " ".repeat(err.pos) & "^\n```\n" &
           err.msg
  Message(accent: acMiss, command: command, isError: true,
          blocks: @[Block(kind: bkText, markdown: md)])
