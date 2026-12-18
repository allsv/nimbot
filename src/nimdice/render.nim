## Roll results and errors -> `Message`.

import std/strutils
import ast, dice, faces, message, parser

const
  MaxDiceShown* = 40
  MaxCustomId = 100  # Discord's custom_id limit

func state(d: DieRoll): DieState =
  if dfCrit in d.flags or dfNat20 in d.flags: dsPositive
  elif dfMiss in d.flags or dfNat1 in d.flags: dsNegative
  elif dfDropped in d.flags: dsDropped
  else: dsNeutral

func collectDice(t: Trace, views: var seq[DieView]) =
  if t.node.kind == nkDice:
    for d in t.dice:
      let specs = faceSpecsFor(d, t.node.die)
      for i, (found, spec) in specs:
        views.add DieView(face: if found: spec.key else: "",
                          text: $d.faces[i], state: d.state)
  for c in t.children: collectDice(c, views)

func dieText(d: DieRoll): string =
  if dfDropped in d.flags: "~~" & $d.value & "~~"
  elif dfCrit in d.flags: "**" & $d.value & "**"
  else: $d.value

func calcText(t: Trace): string =
  case t.node.kind
  of nkNum: $t.node.num
  of nkDice:
    var parts: seq[string]
    for d in t.dice: parts.add d.dieText
    "[" & parts.join(", ") & "]"
  of nkNeg: "-" & calcText(t.children[0])
  of nkAdd, nkSub, nkMul, nkDiv:
    let op = case t.node.kind
      of nkAdd: " + "
      of nkSub: " - "
      of nkMul: " * "
      else: " / "
    var sides: array[2, string]
    for i in 0..1:
      sides[i] = calcText(t.children[i])
      if t.node.kind in {nkMul, nkDiv} and
          t.children[i].node.kind in {nkAdd, nkSub}:
        sides[i] = "(" & sides[i] & ")"
    sides[0] & op & sides[1]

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
  ## One dice block and one text block per result, then "Roll again".
  result = Message(command: command)
  var all: set[Outcome]
  for r in results:
    all.incl r.outcomes
    var views: seq[DieView]
    collectDice(r.trace, views)
    var dice = Block(kind: bkDice)
    dice.more = max(0, views.len - MaxDiceShown)
    dice.dice = views[0 ..< min(views.len, MaxDiceShown)]
    result.blocks.add dice
    var md = "## Total " & $r.total
    let tags = labels(r.outcomes)
    if tags.len > 0: md.add "\n" & tags
    md.add "\n-# " & $roll & " · " & calcText(r.trace)
    result.blocks.add Block(kind: bkText, markdown: md)
  result.accent = accentOf(all)
  let again = "roll:" & command & " " & $roll
  if again.len <= MaxCustomId:
    result.blocks.add Block(kind: bkButtons,
                            buttons: @[("Roll again", again)])

func renderError*(command, input: string, err: DiceError): Message =
  ## The input with a marker under the offending character, then the error.
  let md = "```\n" & input & "\n" & " ".repeat(err.pos) & "^\n```\n" &
           err.msg
  Message(accent: acNegative, command: command,
          blocks: @[Block(kind: bkText, markdown: md)])
