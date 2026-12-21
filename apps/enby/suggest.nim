## Suggestions for the command picker, from the same tables the parser
## reads.

import std/strutils
import nimdice

type
  Suggestion* = object
    insert*: string  ## the whole line after picking this suggestion
    title*: string
    desc*: string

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
  for c in completions(line[space + 1 .. ^1], profile):
    if result.len < limit:
      result.add Suggestion(insert: line[0 .. space] & c.text, title: c.word,
                            desc: c.desc)
