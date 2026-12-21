## Rolls a parsed `Roll` and records every die in a trace. Works with any
## roller `R` that has `proc roll(r: var R, sides: int): int` (1..sides).

import std/math
import ast, dice, nimble, syntax

export dice

const MaxMagnitude: Num = 1'i64 shl 53

func modArg(n: Node, kind: ModKind, default: int): (bool, int) =
  for m in n.mods:
    if m.kind == kind: return (true, if m.hasArg: m.arg else: default)

proc rollGeneric[R](c: var Ctx, rng: var R, n: Node): seq[DieRoll] =
  for _ in 1..n.count:
    result.add c.rollOne(rng, n)
  let (reroll, rerollAt) = n.modArg(mkReroll, 1)
  let (rerollAll, rerollAllAt) = n.modArg(mkRerollAll, 1)
  for d in result.mitems:
    if reroll and d.value <= rerollAt:
      d = c.rollOne(rng, n)
      d.flags.incl dfRerolled
    while rerollAll and d.value <= rerollAllAt and not c.failed:
      d = c.rollOne(rng, n)
      d.flags.incl dfRerolled
  let (explode, explodeAt) = n.modArg(mkExplode, n.sides)
  if explode:
    var i = 0
    while i < result.len and not c.failed:
      if result[i].value >= explodeAt:
        result[i].flags.incl dfExploded
        var extra = c.rollOne(rng, n)
        extra.flags.incl dfFromExplosion
        result.add extra
      inc i
  let (compound, compoundAt) = n.modArg(mkCompound, n.sides)
  if compound:
    for d in result.mitems:
      var last = d.value
      while last >= compoundAt and not c.failed:
        let more = c.rollOne(rng, n)
        d.flags.incl dfExploded
        d.faces.add more.faces
        last = more.value
        d.value += last
  for m in n.mods:
    let k = if m.hasArg: m.arg else: 1
    case m.kind
    of mkKeep: result.dropBy(result.alive - k, highest = false)
    of mkKeepLow: result.dropBy(result.alive - k, highest = true)
    of mkDropLow: result.dropBy(k, highest = false)
    of mkDropHigh: result.dropBy(k, highest = true)
    else: discard

func termValue(n: Node, dice: var seq[DieRoll]): Num =
  let (counting, atLeast) = n.modArg(mkSuccess, 0)
  if not counting:
    for d in dice:
      if dfDropped notin d.flags: result += d.value
    return
  let (failing, atMost) = n.modArg(mkFailure, 1)
  for d in dice.mitems:
    if dfDropped in d.flags: continue
    if d.value >= atLeast:
      d.flags.incl dfSuccess
      inc result
    elif failing and d.value <= atMost:
      d.flags.incl dfFailure
      dec result

func isNimbleTerm(roll: Roll, n: Node): bool =
  n.kind == nkDice and roll.profile != prNone and n.die == dkStd and
    n.mods.len == 0

func advTerm(roll: Roll): Node =
  ## Advantage goes to the d20 check if there is one, else to the first
  ## plain term (the one holding the Primary Die).
  var terms: seq[Node]
  var stack = @[roll.expr]
  while stack.len > 0:
    let n = stack.pop
    case n.kind
    of nkDice:
      if roll.isNimbleTerm(n): terms.add n
    of nkNeg: stack.add n.operand
    of nkAdd, nkSub, nkMul, nkDiv: stack.add [n.rhs, n.lhs]
    of nkNum: discard
  for n in terms:
    if n.sides == 20 and wkAttack notin roll.words: return n
  if terms.len > 0: terms[0] else: nil

func markExtremes(dice: var seq[DieRoll], n: Node) =
  ## Plain rolls flag kept dice at their highest or lowest face, for
  ## display only.
  let (lo, hi) = n.valueRange
  for d in dice.mitems:
    if dfDropped in d.flags: continue
    if d.value >= hi: d.flags.incl dfMax
    elif d.value <= lo: d.flags.incl dfMin

func keptDice(t: Trace, kept: var seq[DieRoll]) =
  for d in t.dice:
    if dfDropped notin d.flags: kept.add d
  for child in t.children: keptDice(child, kept)

proc evalNode[R](c: var Ctx, rng: var R, roll: Roll, n: Node): Trace =
  result = Trace(node: n)
  if c.failed: return
  case n.kind
  of nkNum:
    result.value = n.num
  of nkDice:
    result.dice =
      if roll.isNimbleTerm(n):
        inc c.nimbleTerms
        c.rollNimbleTerm(rng, roll, n)
      else:
        c.rollGeneric(rng, n)
    if roll.profile == prNone: markExtremes(result.dice, n)
    result.value = termValue(n, result.dice)
  of nkNeg:
    let x = c.evalNode(rng, roll, n.operand)
    result.children = @[x]
    result.value = -x.value
  of nkAdd, nkSub, nkMul, nkDiv:
    let a = c.evalNode(rng, roll, n.lhs)
    let b = c.evalNode(rng, roll, n.rhs)
    result.children = @[a, b]
    if c.failed: return
    case n.kind
    of nkAdd: result.value = a.value + b.value
    of nkSub: result.value = a.value - b.value
    of nkMul:
      if a.value != 0 and abs(b.value) > MaxMagnitude div abs(a.value):
        c.fail("result too large", n.pos)
        return
      result.value = a.value * b.value
    else:
      if b.value == 0:
        c.fail("division by zero", n.pos)
        return
      result.value = floorDiv(a.value, b.value)
  if abs(result.value) > MaxMagnitude:
    c.fail("result too large", n.pos)

proc evaluate*[R](roll: Roll, rng: var R): Res[seq[RollResult]] =
  ## Rolls `roll` once per repeat; every die counts toward the budget.
  var c = Ctx(budget: MaxDicePerRoll, advTerm: advTerm(roll))
  var results: seq[RollResult]
  for _ in 1..roll.repeat:
    c.outcomes = {}
    c.primaryTaken = false
    let t = c.evalNode(rng, roll, roll.expr)
    if c.failed: break
    var r = RollResult(trace: t, total: t.value, outcomes: c.outcomes)
    if roll.profile == prNone:
      var kept: seq[DieRoll]
      keptDice(t, kept)
      if kept.len == 1:
        if dfMax in kept[0].flags: r.outcomes.incl ocTop
        elif dfMin in kept[0].flags: r.outcomes.incl ocBottom
    if ocMiss in r.outcomes: r.total = 0  # a book miss has no effect
    if roll.hasTarget:
      r.outcomes.incl(if r.total >= roll.target: ocPass else: ocFail)
    results.add r
  if not c.failed and roll.words.card > 0 and c.nimbleTerms == 0:
    for w in roll.words:
      c.fail("'" & taught(w) & "' needs plain dice like 2d6", 0)
      break
  if c.failed: failure[seq[RollResult]](c.err.msg, c.err.pos)
  else: success(results)
