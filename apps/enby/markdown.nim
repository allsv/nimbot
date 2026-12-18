## The Discord markdown subset that `render.nim` emits, split into styled
## spans for drawing.

import std/strutils

type
  LineStyle* = enum
    lsBody, lsHeader, lsSubtext, lsCode

  Span* = object
    text*: string
    bold*, italic*, strike*: bool

func parseSpans(s: string): seq[Span] =
  var cur = Span()
  var i = 0
  template flush() =
    if cur.text.len > 0:
      result.add cur
      cur.text = ""
  while i < s.len:
    if s[i] == '\\' and i + 1 < s.len and s[i + 1] in {'\\', '*', '_', '~', '`', '|', '>', '#'}:
      cur.text.add s[i + 1]
      i += 2
      continue
    var marker = ""
    if s.continuesWith("**", i): marker = "**"
    elif s.continuesWith("~~", i): marker = "~~"
    elif s[i] == '*': marker = "*"
    let closing = if marker.len > 0: s.find(marker, i + marker.len) else: -1
    let opening = case marker
      of "**": not cur.bold
      of "~~": not cur.strike
      of "*": not cur.italic
      else: false
    # An opening marker hugs its text, as in Discord: "2 * 3" stays literal.
    let hugs = i + marker.len < s.len and s[i + marker.len] != ' '
    if marker.len > 0 and (not opening or (closing >= 0 and hugs)):
      flush()
      case marker
      of "**": cur.bold = not cur.bold
      of "~~": cur.strike = not cur.strike
      else: cur.italic = not cur.italic
      i += marker.len
    else:
      cur.text.add s[i]
      inc i
  flush()

func parseLine*(line: string): (LineStyle, seq[Span]) =
  if line.startsWith("## "): (lsHeader, parseSpans(line[3 .. ^1]))
  elif line.startsWith("-# "): (lsSubtext, parseSpans(line[3 .. ^1]))
  else: (lsBody, parseSpans(line))

func parseBlock*(md: string): seq[(LineStyle, seq[Span])] =
  ## Lines of a block; lines inside ``` fences are literal code.
  var code = false
  for line in md.splitLines:
    if line.startsWith("```"):
      code = not code
    elif code:
      result.add (lsCode, @[Span(text: line)])
    else:
      result.add parseLine(line)
