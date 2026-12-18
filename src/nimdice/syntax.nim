## Every spelling of the notation, in one place. The first spelling of a
## kind is the taught form; the others are accepted aliases.

import std/[algorithm, macros, sequtils, strutils]

type
  ModKind* = enum
    mkKeep, mkKeepLow, mkDropLow, mkDropHigh, mkExplode, mkCompound,
    mkReroll, mkRerollAll, mkSuccess, mkFailure

  WordKind* = enum
    wkAdv, wkAdv2, wkAdv3, wkDis, wkDis2, wkDis3, wkVicious, wkNoCrit,
    wkNoMiss, wkOpen, wkAttack

  Spelling*[T] = object
    text*: string
    kind*: T
    desc*: string

func sp[T](text: string, kind: T, desc = ""): Spelling[T] =
  Spelling[T](text: text, kind: kind, desc: desc)

const
  ModSpellings*: seq[Spelling[ModKind]] = @[
    sp("k", mkKeep, "keep highest"),
    sp("kh", mkKeep),
    sp("kl", mkKeepLow, "keep lowest"),
    sp("dl", mkDropLow, "drop lowest"),
    sp("dh", mkDropHigh, "drop highest"),
    sp("e", mkExplode, "explode on max, or on N and over"),
    sp("!", mkExplode),
    sp("ec", mkCompound, "explode into the same die"),
    sp("!!", mkCompound),
    sp("r", mkReroll, "reroll once on 1, or on N and under"),
    sp("rr", mkRerollAll, "reroll until above 1, or above N"),
    sp("s", mkSuccess, "count dice showing N or more"),
    sp(">=", mkSuccess),
    sp("f", mkFailure, "subtract dice showing N or less")]

  WordSpellings*: seq[Spelling[WordKind]] = @[
    sp("adv", wkAdv, "advantage"),
    sp("adv2", wkAdv2, "double advantage"),
    sp("adv3", wkAdv3, "triple advantage"),
    sp("dis", wkDis, "disadvantage"),
    sp("dis2", wkDis2, "double disadvantage"),
    sp("dis3", wkDis3, "triple disadvantage"),
    sp("vic", wkVicious, "vicious"),
    sp("nocrit", wkNoCrit, "cannot crit"),
    sp("nomiss", wkNoMiss, "cannot miss"),
    sp("open", wkOpen, "create an opening"),
    sp("atk", wkAttack, "read d20s as damage")]

func pairsOf[T](table: seq[Spelling[T]]): seq[(string, int)] =
  table.mapIt((it.text, it.kind.ord))

macro genMatcher*(name: untyped, T: typedesc,
                  table: static[seq[(string, int)]]): untyped =
  ## Defines `func name(s: string, pos: int): (bool, T, int)` returning the
  ## longest spelling in `table` that starts at `pos`: (found, kind, length).
  if table.len == 0:
    error("genMatcher needs at least one spelling", name)
  var seen: seq[string]
  for (text, _) in table:
    if text in seen: error("duplicate spelling: " & text, name)
    seen.add text
  let s = ident"s"
  let pos = ident"pos"
  let lower = bindSym("toLowerAscii", brOpen)
  var body = newStmtList()
  let lengths = table.mapIt(it[0].len).deduplicate.sorted(Descending)
  for n in lengths:
    var cs = nnkCaseStmt.newTree(
      newCall(lower, quote do: `s`[`pos` ..< `pos` + `n`]))
    for (text, kind) in table:
      if text.len == n:
        cs.add nnkOfBranch.newTree(newLit(text), quote do:
          return (true, `T`(`kind`), `n`))
    cs.add nnkElse.newTree(nnkDiscardStmt.newTree(newEmptyNode()))
    body.add quote do:
      if `pos` + `n` <= `s`.len: `cs`
  body.add quote do: (false, default(`T`), 0)
  result = quote do:
    func `name`*(`s`: string, `pos`: int): (bool, `T`, int) = `body`

genMatcher(matchMod, ModKind, pairsOf(ModSpellings))
genMatcher(matchWord, WordKind, pairsOf(WordSpellings))

func taught*(k: ModKind): string =
  for s in ModSpellings:
    if s.kind == k: return s.text

func taught*(k: WordKind): string =
  for s in WordSpellings:
    if s.kind == k: return s.text

const HelpLines*: seq[string] = static:
  var lines: seq[string]
  for k in ModKind:
    for s in ModSpellings:
      if s.kind == k and s.desc.len > 0: lines.add s.text & "  " & s.desc
  for k in WordKind:
    for s in WordSpellings:
      if s.kind == k and s.desc.len > 0: lines.add s.text & "  " & s.desc
  lines
