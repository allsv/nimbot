## Dice rolls and the per-roll context shared by the generic and Nimble
## rules.

import std/algorithm
import ast

type
  DieFlag* = enum
    dfDropped, dfFromExplosion, dfExploded, dfRerolled, dfSuccess,
    dfFailure, dfCrit, dfMiss, dfNat1, dfNat20, dfVicious,
    dfMax, dfMin  ## plain rolls: highest or lowest face, no rule effect

  DieRoll* = object
    value*: Num
    faces*: seq[int]  ## the physical faces, e.g. [5, 7] for a d% of 57
    sides*: int       ## nominal size, so max is `sides`
    flags*: set[DieFlag]

  Outcome* = enum
    ocCrit, ocMiss, ocNat1, ocNat20, ocPass, ocFail,
    ocTop, ocBottom  ## plain rolls decided by one die at an extreme

  Trace* = ref object
    node*: Node
    value*: Num
    dice*: seq[DieRoll]        ## for dice nodes
    children*: seq[Trace]      ## operands, in order

  RollResult* = object
    trace*: Trace
    total*: Num
    outcomes*: set[Outcome]

  Ctx* = object
    budget*: int  ## dice still allowed in this roll
    failed*: bool
    err*: DiceError
    outcomes*: set[Outcome]
    primaryTaken*: bool  ## book rules: the Primary Die is already chosen
    nimbleTerms*: int    ## dice terms rolled under a profile
    advTerm*: Node       ## the one term advantage words apply to

func fail*(c: var Ctx, msg: string, pos: int) =
  if not c.failed:
    c.failed = true
    c.err = DiceError(msg: msg, pos: pos)

proc face*[R](c: var Ctx, rng: var R, sides, pos: int): int =
  ## One physical die, charged against the roll's dice budget.
  if c.budget <= 0:
    c.fail("at most " & $MaxDicePerRoll & " dice per roll", pos)
    return 1
  dec c.budget
  rng.roll(sides)

proc rollOne*[R](c: var Ctx, rng: var R, n: Node): DieRoll =
  result.sides = n.sides
  case n.die
  of dkStd:
    let f = c.face(rng, n.sides, n.pos)
    result.faces = @[f]
    result.value = f
  of dkFudge:
    let f = c.face(rng, 6, n.pos)
    result.faces = @[f]
    result.value = (f - 1) div 2 - 1
  of dkPercent:
    let t = c.face(rng, 10, n.pos)
    let u = c.face(rng, 10, n.pos)
    result.faces = @[t, u]
    result.value = (t mod 10) * 10 + u mod 10
    if result.value == 0: result.value = 100
  of dkHalf:
    let f = c.face(rng, n.sides * 2, n.pos)
    result.faces = @[f]
    result.value = (f + 1) div 2
  of dkDigits:
    let size = n.sides div 11
    let l = c.face(rng, size, n.pos)
    let r = c.face(rng, size, n.pos)
    result.faces = @[l, r]
    result.value = l * 10 + r

func valueRange*(n: Node): (Num, Num) =
  ## The lowest and highest value one die of this term can show.
  case n.die
  of dkFudge: (-1'i64, 1'i64)
  of dkDigits: (11'i64, Num(n.sides))
  else: (1'i64, Num(n.sides))

func dropBy*(dice: var seq[DieRoll], count: int, highest: bool) =
  ## Drops `count` live dice, lowest (or highest) first, earliest on ties.
  # Sorting (value, index) pairs keeps roll order among equal values.
  var order: seq[(Num, int)]
  for i, d in dice:
    if dfDropped notin d.flags:
      order.add ((if highest: -d.value else: d.value), i)
  order.sort()
  for k in 0 ..< min(count, order.len):
    dice[order[k][1]].flags.incl dfDropped

func alive*(dice: seq[DieRoll]): int =
  for d in dice:
    if dfDropped notin d.flags: inc result
