## Hints while typing notation, shared by enby's picker and the bot's
## autocomplete: example rolls, the typed text checked, and completions of
## the letters being typed.

import std/[strutils, unicode]
import ast, parser, syntax

type
  Completion* = object
    text*: string  ## the whole notation with the letters completed
    word*: string  ## the spelling offered, e.g. "adv"
    desc*: string

  Hint* = object
    name*, value*: string  ## shown, and put in the field when picked

const
  MaxChoice = 100  # Discord's limit for a choice's name and its value
  PlainExamples = ["2d6+3", "d20+5 vs 15", "4d6dl x6", "d%"]
  NimbleExamples = ["2d6 adv", "atk 2d6 vic", "d20+4 vs 12", "d8 dis"]

func completions*(text: string, profile: Profile): seq[Completion] =
  ## Letters at the end of `text` completed: letters glued to a die, then
  ## Nimble words for the Nimble commands.
  var start = text.len
  while start > 0 and text[start - 1] in Letters: dec start
  let fragment = text[start .. ^1].toLowerAscii
  if fragment.len == 0: return
  let token = text[text.rfind(' ') + 1 .. ^1]
  # letters right after a die: "4d6d" yes, "2d" no (that d makes the die)
  let glued = 'd' in token[0 ..< token.len - fragment.len].toLowerAscii
  template offer(sp: untyped) =
    if sp.desc.len > 0 and sp.text.startsWith(fragment):
      result.add Completion(text: text[0 ..< start] & sp.text, word: sp.text,
                            desc: sp.desc)
  if glued:
    for sp in ModSpellings: offer(sp)
  if profile != prNone:
    for sp in WordSpellings: offer(sp)

func clip(s: string): string =
  if s.runeLen <= MaxChoice: s else: s.runeSubStr(0, MaxChoice - 1) & "…"

func hints*(text: string, profile: Profile, limit = 25): seq[Hint] =
  ## Choices for Discord's autocomplete; none longer than Discord allows.
  template add(shown, picked: string) =
    if result.len < limit and picked.runeLen in 1..MaxChoice:
      result.add Hint(name: clip(shown), value: picked)
  let typed = text.strip
  if typed.len == 0:
    for e in (if profile == prNone: PlainExamples else: NimbleExamples):
      add(e, e)
    return
  let parsed = parseRoll(typed, profile)
  let words = completions(typed, profile)
  # Half a word is shown completed, not as an error.
  if parsed.ok: add(typed, typed)
  elif words.len == 0: add(typed & " · " & parsed.err.msg, typed)
  for c in words:
    add(c.text & " · " & c.desc, c.text)
