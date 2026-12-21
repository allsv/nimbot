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
  ## Commands while the first word is typed, matched anywhere in the name
  ## with those that start with it first, as Discord's picker does; after
  ## a command, the bot's own autocomplete choices.
  if not line.startsWith("/"): return
  let space = line.find(' ')
  if space < 0:
    let typed = line[1 .. ^1]
    for starts in [true, false]:
      for c in Commands:
        if typed in c.name and c.name.startsWith(typed) == starts and
            result.len < limit:
          result.add Suggestion(insert: "/" & c.name & " ",
                                title: "/" & c.name, desc: c.desc)
    return
  let (known, profile) = profileOf(line[0 ..< space])
  if not known: return
  for h in hints(line[space + 1 .. ^1], profile, limit):
    result.add Suggestion(insert: line[0 .. space] & h.value, title: h.name)
