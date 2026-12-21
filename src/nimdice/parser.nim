## Notation text -> `Roll`. Scans the text directly; operator precedence
## is a Pratt loop over `BindingPower`.

import std/[strutils, unicode]
import ast, syntax

const
  MaxNumber: Num = 1_000_000_000_000_000  # 10^15, below 2^53
  MaxDepth = 50
  MaxOperators = 200
  BindingPower = [('+', 10, nkAdd), ('-', 10, nkSub), ('*', 20, nkMul),
                  ('/', 20, nkDiv)]
  PrefixPower = 30

type
  Parser = object
    t: string
    i: int
    profile: Profile
    failed: bool
    err: DiceError
    depth, operators: int
    gluedWords: set[WordKind]  ## non-advantage words glued to a die

func fail(p: var Parser, msg: string, pos: int) =
  if not p.failed:
    p.failed = true
    p.err = DiceError(msg: msg, pos: pos)

func peek(p: Parser, ahead = 0): char =
  let j = p.i + ahead
  if j < p.t.len: p.t[j].toLowerAscii else: '\0'

func skipSpaces(p: var Parser) =
  while p.i < p.t.len and p.t[p.i] in Whitespace: inc p.i

func readInt(p: var Parser): Num =
  ## Reads digits at the cursor; the caller checks there is one.
  let start = p.i
  while p.peek in Digits:
    if result > MaxNumber div 10:
      p.fail("number too large", start)
      return
    result = result * 10 + Num(p.peek.ord - '0'.ord)
    inc p.i

func wordEnd(p: Parser, n: int): bool =
  p.peek(n) notin Letters + Digits

func levelEnd(p: Parser, kind: WordKind, len: int): int =
  ## Where an advantage word's level ends: `adv5` is one word.
  result = len
  if kind in {wkAdv, wkDis}:
    while p.peek(result) in Digits: inc result

func level(p: var Parser, len, after: int): int =
  ## The level written after `adv` or `dis`; 1 when there is none.
  let digits = p.t[p.i + len ..< p.i + after]
  if digits.len == 0: return 1
  result = if digits.len <= 4: parseInt(digits) else: 0
  if result notin 1..MaxDicePerTerm:
    p.fail("advantage levels go from 1 to " & $MaxDicePerTerm, p.i)

func parseLabel(p: var Parser): string =
  let start = p.i
  inc p.i
  let close = p.t.find(']', p.i)
  if close < 0:
    p.fail("labels end with ']'", start)
    return
  if close - p.i > MaxLabel:
    p.fail("labels are at most " & $MaxLabel & " characters", start)
    return
  result = p.t[p.i ..< close]
  p.i = close + 1

func dieKind(sides: int): DieKind =
  case sides
  of 100: dkPercent
  of 3, 5: dkHalf
  of 44, 66, 88: dkDigits
  else: dkStd

func parseMods(p: var Parser, n: Node) =
  var seen: set[ModKind]
  while not p.failed:
    let save = p.i
    p.skipSpaces
    if p.peek == 'r' and p.peek(1) == 'o':
      p.fail("use 'r' to reroll once or 'rr' to reroll until above", p.i)
      return
    let (found, kind, len) = matchMod(p.t, p.i)
    if not found:
      p.i = save
      break
    let at = p.i
    if n.die in {dkFudge, dkDigits}:
      p.fail("letters do not work on dF, d44, d66 or d88", at)
      return
    if kind in seen:
      p.fail("'" & taught(kind) & "' appears twice", at)
      return
    if kind == mkFailure and mkSuccess notin seen:
      p.fail("'f' needs an 's' before it", at)
      return
    seen.incl kind
    p.i += len
    var m = Modifier(kind: kind)
    if p.peek in Digits:
      m.arg = int(min(p.readInt, Num(MaxSides)))
      m.hasArg = true
    case kind
    of mkKeep, mkKeepLow:
      let keep = if m.hasArg: m.arg else: 1
      if keep < 1: p.fail("keep at least one die", at)
      elif keep >= n.count: p.fail("keep fewer dice than you roll", at)
    of mkDropLow, mkDropHigh:
      let drop = if m.hasArg: m.arg else: 1
      if drop >= n.count: p.fail("drop fewer dice than you roll", at)
    of mkSuccess:
      if not m.hasArg: p.fail("'s' needs a number, like s8", at)
    of mkExplode, mkCompound:
      if (if m.hasArg: m.arg else: n.sides) < 2:
        p.fail("'" & taught(kind) & "' would never stop; use " &
               taught(kind) & "2 or more", at)
    of mkRerollAll:
      if (if m.hasArg: m.arg else: 1) >= n.sides:
        p.fail("'rr' would never stop on a d" & $n.sides & "; use rr" &
               $(n.sides - 1) & " or less", at)
    else: discard
    n.mods.add m
  # Words glued to a die chain (`2d6advvic`); advantage words stay with
  # this die, the others describe the whole roll.
  while not p.failed:
    let (found, kind, len) = matchWord(p.t, p.i)
    if not found: break
    let after = p.levelEnd(kind, len)
    if not p.wordEnd(after) and not matchWord(p.t, p.i + after)[0]: break
    if p.profile == prNone:
      p.fail("'" & p.t[p.i ..< p.i + len] &
             "' only works in /nimroll and /nimraw", p.i)
    elif kind notin {wkAdv, wkDis}:
      p.gluedWords.incl kind
    elif n.mods.len > 0 or n.die != dkStd:
      p.fail("'" & taught(kind) & "' needs plain dice like 2d6", p.i)
    elif kind == wkAdv: n.adv += p.level(len, after)
    else: n.dis += p.level(len, after)
    p.i += after
  let save = p.i
  p.skipSpaces
  if p.peek == '[': n.label = p.parseLabel
  else: p.i = save

func parseDice(p: var Parser, count: Num, start: int): Node =
  inc p.i  # the 'd'
  result = Node(kind: nkDice, pos: start)
  if count < 1: p.fail("roll at least one die", start)
  elif count > MaxDicePerTerm:
    p.fail("at most " & $MaxDicePerTerm & " dice in one term", start)
  else: result.count = int(count)
  case p.peek
  of '%':
    inc p.i
    result.sides = 100
    result.die = dkPercent
  of 'f':
    inc p.i
    result.sides = 6
    result.die = dkFudge
  of Digits:
    let at = p.i
    let sides = p.readInt
    if sides < 1: p.fail("a die needs at least one side", at)
    elif sides > MaxSides: p.fail("at most " & $MaxSides & " sides", at)
    else: result.sides = int(sides)
    result.die = dieKind(result.sides)
  else:
    p.fail("expected a number of sides after 'd'", p.i)
    return
  p.parseMods(result)

func parseExpr(p: var Parser, minPower: int): Node

func parsePrefix(p: var Parser): Node =
  p.skipSpaces
  let start = p.i
  case p.peek
  of '-', '(':
    inc p.depth
    if p.depth > MaxDepth:
      p.fail("at most " & $MaxDepth & " nested levels", start)
      return Node(kind: nkNum, pos: start)
    inc p.i
    if p.t[start] == '-':
      result = Node(kind: nkNeg, pos: start, operand: p.parseExpr(PrefixPower))
    else:
      result = p.parseExpr(0)
      p.skipSpaces
      if p.peek != ')': p.fail("missing ')'", p.i)
      else: inc p.i
    dec p.depth
  of 'd':
    result = p.parseDice(1, start)
  of Digits:
    let n = p.readInt
    result = if p.peek == 'd': p.parseDice(n, start)
             else: Node(kind: nkNum, pos: start, num: n)
  else:
    p.fail("expected a number, a die or '('", start)
    result = Node(kind: nkNum, pos: start)

func parseExpr(p: var Parser, minPower: int): Node =
  result = p.parsePrefix
  while not p.failed:
    let save = p.i
    p.skipSpaces
    var matched = false
    for (op, power, kind) in BindingPower:
      if p.peek == op and power > minPower:
        let at = p.i
        inc p.operators
        if p.operators > MaxOperators:
          p.fail("at most " & $MaxOperators & " operators per roll", at)
          return
        inc p.i
        let rhs = p.parseExpr(power)
        result = case kind
          of nkAdd: Node(kind: nkAdd, pos: at, lhs: result, rhs: rhs)
          of nkSub: Node(kind: nkSub, pos: at, lhs: result, rhs: rhs)
          of nkMul: Node(kind: nkMul, pos: at, lhs: result, rhs: rhs)
          else: Node(kind: nkDiv, pos: at, lhs: result, rhs: rhs)
        matched = true
        break
    if not matched:
      p.i = save
      return

func parseWord(p: var Parser, roll: var Roll): bool =
  ## Reads a Nimble word at the cursor if there is one.
  let (found, kind, len) = matchWord(p.t, p.i)
  if not found: return false
  let after = p.levelEnd(kind, len)
  if not p.wordEnd(after): return false
  if p.profile == prNone:
    p.fail("'" & p.t[p.i ..< p.i + len] &
           "' only works in /nimroll and /nimraw", p.i)
  roll.words.incl kind
  if kind == wkAdv: roll.adv += p.level(len, after)
  elif kind == wkDis: roll.dis += p.level(len, after)
  p.i += after
  true

func parseRoll*(text: string, profile: Profile): Res[Roll] =
  ## Parses notation typed by a player. Errors carry a 0-based position.
  var p = Parser(t: text, profile: profile)
  var roll = Roll(profile: profile, repeat: 1)
  p.skipSpaces
  while not p.failed and p.parseWord(roll): p.skipSpaces
  if not p.failed: roll.expr = p.parseExpr(0)
  while not p.failed:
    p.skipSpaces
    if p.i >= p.t.len: break
    let at = p.i
    if p.peek == 'v' and p.peek(1) == 's' and p.wordEnd(2):
      p.i += 2
      p.skipSpaces
      let neg = p.peek == '-'
      if neg: inc p.i
      if p.peek notin Digits:
        p.fail("expected a number after 'vs'", p.i)
        break
      roll.target = (if neg: -1 else: 1) * p.readInt
      roll.hasTarget = true
    elif p.peek == 'x' and p.peek(1) in Digits:
      inc p.i
      let n = p.readInt
      if n < 1 or n > MaxRepeat:
        p.fail("at most " & $MaxRepeat & " repeats", at)
      else: roll.repeat = int(n)
    elif p.peek == '[':
      roll.label = p.parseLabel
    elif not p.parseWord(roll):
      p.fail("unexpected '" & p.t[p.i ..< p.i + p.t.runeLenAt(p.i)] & "'",
             at)
  roll.words.incl p.gluedWords
  if p.failed: failure[Roll](p.err.msg, p.err.pos)
  else: success(roll)

func levelText(kind: WordKind, level: int): string =
  ## `adv` for one level, `adv5` for five; nothing for none.
  if level == 0: "" elif level == 1: taught(kind) else: taught(kind) & $level

func power*(n: Node): int =
  ## Binding strength, for printing brackets only where needed.
  case n.kind
  of nkAdd, nkSub: 10
  of nkMul, nkDiv: 20
  of nkNeg: PrefixPower
  else: 100

func `$`*(n: Node): string =
  case n.kind
  of nkNum: $n.num
  of nkDice:
    var s = (if n.count == 1: "" else: $n.count) & "d"
    s.add(case n.die
          of dkFudge: "F"
          of dkPercent: "%"
          else: $n.sides)
    for m in n.mods:
      s.add taught(m.kind)
      if m.hasArg: s.add $m.arg
    s.add levelText(wkAdv, n.adv) & levelText(wkDis, n.dis)
    if n.label.len > 0: s.add "[" & n.label & "]"
    s
  of nkNeg:
    "-" & (if n.operand.power < PrefixPower: "(" & $n.operand & ")"
           else: $n.operand)
  of nkAdd, nkSub, nkMul, nkDiv:
    let op = case n.kind
      of nkAdd: " + "
      of nkSub: " - "
      of nkMul: " * "
      else: " / "
    let l = if n.lhs.power < n.power: "(" & $n.lhs & ")" else: $n.lhs
    let r = if n.rhs.power <= n.power and n.rhs.kind notin {nkNum, nkDice}:
              "(" & $n.rhs & ")"
            else: $n.rhs
    l & op & r

func `$`*(r: Roll): string =
  ## The roll in its taught spelling.
  for w in r.words:
    if w == wkAttack: result.add taught(w) & " "
  result.add $r.expr
  for w in r.words:
    case w
    of wkAttack: discard
    of wkAdv: result.add " " & levelText(wkAdv, r.adv)
    of wkDis: result.add " " & levelText(wkDis, r.dis)
    else: result.add " " & taught(w)
  if r.hasTarget: result.add " vs " & $r.target
  if r.repeat > 1: result.add " x" & $r.repeat
  if r.label.len > 0: result.add " [" & r.label & "]"
