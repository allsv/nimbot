## Nimble rules for `/nimroll` (homebrew) and `/nimraw` (book): checks,
## the Primary Die, misses, crits, Vicious and advantage levels.

import std/deques
import ast, dice, syntax

func advLevel*(words: set[WordKind]): int =
  ## +1..+3 for advantage, -1..-3 for disadvantage; they cancel level for
  ## level.
  var adv, dis = 0
  if wkAdv in words: adv = 1
  if wkAdv2 in words: adv = 2
  if wkAdv3 in words: adv = 3
  if wkDis in words: dis = 1
  if wkDis2 in words: dis = 2
  if wkDis3 in words: dis = 3
  adv - dis

proc followUp[R](c: var Ctx, rng: var R, n: Node,
                 flags: set[DieFlag]): DieRoll =
  result = c.rollOne(rng, n)
  result.flags.incl flags

proc rollNimbleTerm*[R](c: var Ctx, rng: var R, roll: Roll,
                        n: Node): seq[DieRoll] =
  ## Rolls a plain dice term under the roll's profile.
  let level =
    if n.advWords.card > 0: advLevel(n.advWords)
    elif n == c.advTerm: advLevel(roll.words)
    else: 0
  for _ in 1..n.count + abs(level):
    result.add c.rollOne(rng, n)
  result.dropBy(abs(level), highest = level < 0)
  if c.failed: return

  if n.sides == 20 and wkAttack notin roll.words:
    for d in result.mitems:
      if dfDropped in d.flags: continue
      if d.value == 1:
        d.flags.incl dfNat1
        c.outcomes.incl ocNat1
      elif d.value == 20:
        d.flags.incl dfNat20
        c.outcomes.incl ocNat20
    return

  let noCrit = wkNoCrit in roll.words
  let noMiss = wkNoMiss in roll.words
  let open = wkOpen in roll.words
  var crits = initDeque[int]()
  case roll.profile
  of prBook:
    if not c.primaryTaken:
      c.primaryTaken = true
      var p = -1
      for i, d in result:
        if dfDropped notin d.flags:
          p = i
          break
      if open: result[p].value = min(result[p].value + 1, Num(n.sides))
      if result[p].value == n.sides and not noCrit:
        crits.addLast p
      elif result[p].value == 1 and not noMiss:
        result[p].flags.incl dfMiss
        c.outcomes.incl ocMiss
  of prHomebrew:
    for i, d in result.mpairs:
      if dfDropped in d.flags: continue
      if d.value == n.sides and not noCrit:
        crits.addLast i
      elif d.value == 1 and not (noMiss or open):
        d.flags.incl {dfMiss, dfDropped}
  of prNone:
    discard

  # Each crit rolls one follow-up, plus one more with Vicious; follow-ups
  # showing max crit in turn, so chains have no game limit.
  while crits.len > 0 and not c.failed:
    let i = crits.popFirst
    result[i].flags.incl dfCrit
    c.outcomes.incl ocCrit
    var extra = @[c.followUp(rng, n, {dfFromExplosion})]
    if wkVicious in roll.words:
      extra.add c.followUp(rng, n, {dfFromExplosion, dfVicious})
    for d in extra:
      result.add d
      if d.value == n.sides: crits.addLast result.high
