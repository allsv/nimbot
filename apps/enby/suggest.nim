## Suggestions for the command picker, from the same tables the parser
## reads.

import std/strutils
import nimdice

type
  Suggestion* = object
    insert*: string  ## the whole line after picking this suggestion
    title*: string
    desc*: string

func profileOf(name: string): (bool, Profile) =
  for c in Commands:
    if "/" & c.name == name: return (true, c.profile)

func suggest*(line: string, limit = 8): seq[Suggestion] =
  ## Commands while the first word is typed, then letters and words.
  if not line.startsWith("/"): return
  let space = line.find(' ')
  if space < 0:
    for c in Commands:
      if c.name.startsWith(line[1 .. ^1]) and result.len < limit:
        result.add Suggestion(insert: "/" & c.name & " ",
                              title: "/" & c.name, desc: c.desc)
    return
  let (known, profile) = profileOf(line[0 ..< space])
  if not known: return
  var start = line.len
  while start > space + 1 and line[start - 1] in Letters: dec start
  let fragment = line[start .. ^1].toLowerAscii
  if fragment.len == 0: return
  let token = line[line.rfind(' ') + 1 .. ^1]
  let glued = token.len > fragment.len  # letters right after a die
  template offer(sp: untyped) =
    if sp.desc.len > 0 and sp.text.startsWith(fragment) and
        result.len < limit:
      result.add Suggestion(insert: line[0 ..< start] & sp.text,
                            title: sp.text, desc: sp.desc)
  if glued:
    for sp in ModSpellings: offer(sp)
  if profile != prNone:
    for sp in WordSpellings: offer(sp)
