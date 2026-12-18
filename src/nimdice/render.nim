## Roll results and errors -> `Message`.

import std/strutils
import ast, dice, faces, message, parser

const
  MaxDiceShown* = 40
  MaxCustomId = 100  # Discord's custom_id limit
  MaxCalcDice = 20   # dice listed per term in the calculation
  MaxMarkdown = 3500 # under Discord's 4000-character text limit

func escapeMd(s: string): string =
  ## Typed text shown as-is, not as markdown.
  for c in s:
    if c in {'\\', '*', '_', '~', '`', '|', '>', '#'}: result.add '\\'
    result.add c

func capped(md: string): string =
  ## Cuts long markdown on a character boundary.
  if md.len <= MaxMarkdown: return md
  var i = MaxMarkdown - 1
  while i > 0 and (ord(md[i]) and 0xC0) == 0x80: dec i
  md[0 ..< i] & "…"

func state(d: DieRoll): DieState =
  if dfCrit in d.flags or dfNat20 in d.flags: dsPositive
  elif dfMiss in d.flags or dfNat1 in d.flags: dsNegative
  elif dfDropped in d.flags: dsDropped
  else: dsNeutral

func collectDice(t: Trace, views: var seq[DieView], more: var int) =
  ## The first `MaxDiceShown` faces; the rest are only counted.
  if t.node.kind == nkDice:
    for d in t.dice:
      if views.len >= MaxDiceShown:
        more += d.faces.len
        continue
      for i, (found, spec) in faceSpecsFor(d, t.node.die):
        if views.len < MaxDiceShown:
          views.add DieView(face: if found: spec.key else: "",
                            text: $d.faces[i], state: d.state)
        else: inc more
  for c in t.children: collectDice(c, views, more)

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
  if outcomes * {ocMiss, ocNat1, ocFail} != {}: acNegative
  elif outcomes * {ocCrit, ocNat20, ocPass} != {}: acPositive
  else: acNeutral

func renderRoll*(command: string, roll: Roll,
                 results: seq[RollResult]): Message =
  ## One dice block, one text block, then "Roll again". Repeats share both
  ## blocks so a message stays within Discord's component limit.
  result = Message(command: command)
  var all: set[Outcome]
  var views: seq[DieView]
  var more = 0
  var md: string
  let notation = escapeMd($roll)
  if results.len > 1: md = "-# " & notation
  for r in results:
    all.incl r.outcomes
    collectDice(r.trace, views, more)
    let tags = labels(r.outcomes)
    if results.len == 1:
      md = "## Total " & $r.total
      if tags.len > 0: md.add "\n" & tags
      md.add "\n-# " & notation & " · " & calcText(r.trace)
    else:
      if md.len > 0: md.add "\n"
      md.add "**Total " & $r.total & "**"
      if tags.len > 0: md.add "  " & tags
      md.add " · " & calcText(r.trace)
  if views.len > 0:
    result.blocks.add Block(kind: bkDice, dice: views, more: more)
  result.blocks.add Block(kind: bkText, markdown: capped(md))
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
  Message(accent: acNegative, command: command, isError: true,
          blocks: @[Block(kind: bkText, markdown: md)])
