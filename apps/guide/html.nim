## The user guide's markdown as HTML. It covers only what the guide uses:
## anything else raises, so a guide edit can never lose text on the page.

import std/[sequtils, strutils]
import nimdice
import ../enby/markdown
import ../nimbot/emojis

const
  # What the stylesheet calls the parts of a message.
  Accents*: array[Accent, string] = ["", "crit", "miss", "pass", "fail"]
  Lines*: array[LineStyle, string] = ["", "total", "small", ""]

func unknown(line: string) {.noreturn.} =
  raise newException(ValueError, "the guide page cannot draw: " & line)

func escaped(s: string): string =
  s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"),
                 ("\"", "&quot;"))

func exampleRoll*(code: string): tuple[command, dice: string] =
  ## What clicking `code` rolls; empty when it is not a roll. A Nimble word
  ## has no dice of its own, so it gets the guide's.
  if parseRoll(code, prNone).ok: return ("roll", code)
  if parseRoll(code, prHomebrew).ok: return ("nimroll", code)
  if not matchWord(code, 0)[0]: return
  let dice = if code == "atk": "atk 2d20" else: "2d6 " & code
  if parseRoll(dice, prHomebrew).ok: result = ("nimroll", dice)

func inline(s: string, rollable = false): string =
  ## Code, bold and links. A `rollable` code becomes a button, off until the
  ## page's script is there to answer it.
  var i = 0
  while i < s.len:
    if s[i] == '`':
      let stop = s.find('`', i + 1)
      if stop <= i + 1: unknown(s)
      let text = s[i + 1 ..< stop]
      let code = "<code>" & text.escaped & "</code>"
      let (command, dice) = exampleRoll(text)
      i = stop + 1
      if dice == "" or not rollable: result.add code
      else:
        result.add "<span class=\"roll\"><button type=\"button\" disabled " &
          "data-dice=\"" & dice.escaped & "\"" &
          (if command == "roll": "" else: " data-command=\"" & command & "\"") &
          ">" & code & "</button>"
        # A line may break after any button, so a comma is tied to its own.
        if i < s.len and s[i] in {',', '.'}:
          result.add s[i]
          inc i
        result.add "</span>"
    elif s.continuesWith("**", i):
      let stop = s.find("**", i + 2)
      if stop < 0: unknown(s)
      result.add "<strong>" & inline(s[i + 2 ..< stop], rollable) &
        "</strong>"
      i = stop + 2
    elif s[i] == '[':
      let mid = s.find("](", i)
      let stop = s.find(')', max(mid, i))
      if mid < 0 or stop < 0 or not s.continuesWith("https://", mid + 2):
        unknown(s)
      let url = s[mid + 2 ..< stop]
      if url.anyIt(it in {'(', '"'} + Whitespace): unknown(s)
      result.add "<a href=\"" & url.escaped & "\">" &
        inline(s[i + 1 ..< mid]) & "</a>"
      i = stop + 1
    elif s[i] in {'<', '*', '_', '~', '\\'} or s.continuesWith("![", i): unknown(s)
    else:
      result.add ($s[i]).escaped
      inc i

func cells(row: string): seq[string] =
  row.strip.strip(chars = {'|'}).split('|').mapIt(it.strip)

func firstExample(section: openArray[string]): tuple[command, dice: string] =
  ## The first roll in a section's tables; empty when it has none.
  for line in section:
    if line.startsWith("#"): return
    if not line.startsWith("|"): continue
    let parts = line.split('`')
    for k in countup(1, parts.high, 2):
      result = exampleRoll(parts[k])
      if result.dice != "": return

func table(rows: seq[string], rollable: bool): string =
  if rows.len < 2 or not rows[1].allCharsInSet({'|', '-', ' '}):
    unknown(rows[0])
  let head = cells(rows[0])
  result = "<div class=\"table\"><table>\n<thead><tr>"
  for c in head: result.add "<th scope=\"col\">" & inline(c) & "</th>"
  result.add "</tr></thead>\n<tbody>\n"
  for row in rows[2 .. ^1]:
    let row = cells(row)
    if row.len != head.len: unknown(row.join(" | "))
    result.add "<tr>"
    for c in row: result.add "<td>" & inline(c, rollable) & "</td>"
    result.add "</tr>\n"
  result.add "</tbody></table></div>\n"

func sample(shown: seq[string]): Message =
  ## The bot's own message for a result typed in the guide, found by rolling
  ## until one reads the same.
  let roll = parseRoll(shown[^1].split(" · ")[0], prHomebrew)
  if not roll.ok: unknown(shown[^1])
  for seed in 1'u64 .. 50_000'u64:
    var rng = initRng(seed)
    let rolled = evaluate(roll.val, rng)
    if not rolled.ok or shown[0] != "Total " & $rolled.val[0].total: continue
    result = renderRoll("nimroll", roll.val, rolled.val)
    if parseBlock(result.blocks[1].markdown)
        .mapIt(it[1].mapIt(it.text).join) == shown: return
  unknown("no roll gives " & shown.join(", "))

func explained(rows: openArray[string]): string =
  ## A result as the guide types it, `part  note` on every line, drawn as the
  ## bot's message with the notes beside it.
  let typed = rows.mapIt(it.split("  ")[0])
  if typed.len < 3 or typed[^1] != "[Roll again]": unknown(rows[0])
  let message = sample(typed[1 .. ^2])
  var parts = @["<dt class=\"faces\">" & message.blocks[0].dice.mapIt(
    "<img src=\"dice/" & emojiName(it.face, it.state) & ".png\" alt=\"" &
    it.text & "\" width=\"44\" height=\"44\">").join & "</dt>"]
  for (style, spans) in parseBlock(message.blocks[1].markdown):
    var text = ""
    for s in spans:
      let tag = if s.strike: "s" elif s.bold: "b" else: ""
      text.add (if tag == "": s.text.escaped
                else: "<" & tag & ">" & s.text.escaped & "</" & tag & ">")
    parts.add "<dt class=\"" & Lines[style] & "\"><span>" & text & "</span></dt>"
  parts.add "<dt><span class=\"again\">Roll again</span></dt>"
  result = "<dl class=\"card explained " & Accents[message.accent] & "\">\n"
  for i, part in parts:
    result.add "<div>" & part & "<dd>" &
      rows[i][typed[i].len .. ^1].strip.escaped & "</dd></div>\n"
  result.add "</dl>\n"

func codeBlock(rows: openArray[string]): string =
  ## Code; or, for what nimbot answers, the message it sends.
  if rows.len > 0 and rows[0].startsWith("[dice]"): return explained(rows)
  let error = rows.len > 2 and rows[^2].strip == "^"
  let code = if error: rows[0 .. ^2] else: rows[0 .. ^1]
  result = "<pre><code>" & code.join("\n").escaped & "</code></pre>\n"
  if error:
    result = "<div class=\"card miss\">" & result & "<p>" & rows[^1].escaped &
      "</p></div>\n"

func headings(md: string): seq[tuple[level: int, id, text: string]] =
  ## Ids as GitHub makes them, so links work in both places.
  var fenced = false
  for line in md.splitLines:
    if line.startsWith("```"): fenced = not fenced
    if fenced or not line.startsWith("#"): continue
    let level = line.find(' ')
    if level notin 1 .. 3 or line[0 ..< level] != '#'.repeat(level):
      unknown(line)
    let text = line[level + 1 .. ^1].strip
    var id = text.toLowerAscii.replace(' ', '-')
    id = id.filterIt(it in Letters + Digits + {'-'}).join
    let slug = id
    var n = 0
    while result.anyIt(it.id == id):
      inc n
      id = slug & "-" & $n
    result.add (level, id, text)

func firstSentence*(page: string): string =
  ## How the page opens, as plain text that is safe in an attribute.
  let start = page.find("<p>")
  var tag = false
  for c in page[start ..< page.find("</p>", start)]:
    if c == '<': tag = true
    elif c == '>': tag = false
    elif not tag: result.add (if c == '\n': ' ' else: c)
  let stop = result.find(". ")
  if stop >= 0: result.setLen stop + 1

func contentsHtml*(md: string): string =
  ## Links to every section, the page title left out.
  result = "<ul>\n"
  for (level, id, text) in headings(md):
    if level == 1: continue
    result.add (if level == 3: "<li class=\"sub\">" else: "<li>") &
      "<a href=\"#" & id & "\">" & inline(text) & "</a></li>\n"
  result.add "</ul>\n"

func guideHtml*(md: string): string =
  ## A section for every heading. One whose table has rolls to try ends with a
  ## roller, which answers every example in the section.
  let lines = md.splitLines
  let heads = headings(md)
  var head = 0
  var i = 0
  var example: tuple[command, dice: string]  # the open section's first

  func isText(line: string): bool =
    ## A line that carries on the paragraph or list item above it.
    line.strip.len > 0 and line[0] notin {'#', '|'} and
      not line.startsWith("```") and not line.startsWith("- ")

  func checked(line: string): string =
    ## A line of prose, once it is clear that it is not markdown.
    result = line.strip
    if result.len == 0 or line.endsWith("  "): unknown(line)
    for mark in [">", "#", "|", "- ", "+ ", "---", "===", "```"]:
      if result.startsWith(mark): unknown(line)
    let afterNumber = result.strip(trailing = false, chars = Digits)
    if result[0] in Digits and
        (afterNumber.startsWith(". ") or afterNumber.startsWith(") ")):
      unknown(line)

  func sectionEnd(): string =
    if example.dice != "":
      result = "<div class=\"roller\" data-command=\"" & example.command &
        "\" data-dice=\"" & example.dice.escaped & "\"></div>\n"
    if head > 0: result.add "</section>\n"

  while i < lines.len:
    let line = lines[i]
    let rollable = example.dice != ""
    if line.strip.len == 0: inc i
    elif line.startsWith("```"):
      let start = i + 1
      i = start
      while i < lines.len and lines[i].strip != "```": inc i
      if i == lines.len: unknown(line)
      result.add codeBlock(lines[start ..< i])
      inc i
    elif line[0] == '#':
      let (level, id, text) = heads[head]
      result.add sectionEnd()
      example = firstExample(lines.toOpenArray(i + 1, lines.high))
      result.add "<section>\n<h" & $level & " id=\"" & id & "\">" & inline(text) &
        "</h" & $level & ">\n"
      inc head
      inc i
    elif line[0] == '|':
      let start = i
      while i < lines.len and lines[i].startsWith("|"): inc i
      result.add table(lines[start ..< i], rollable)
    elif line.startsWith("- "):
      result.add "<ul>\n"
      while i < lines.len and lines[i].startsWith("- "):
        var item = @[lines[i][2 .. ^1].checked]
        inc i
        while i < lines.len and lines[i].isText:
          item.add lines[i].checked
          inc i
        result.add "<li>" & inline(item.join("\n"), rollable) & "</li>\n"
      result.add "</ul>\n"
    else:
      if line[0] == ' ': unknown(line)
      var text: seq[string]
      while i < lines.len and lines[i].isText:
        text.add lines[i].checked
        inc i
      result.add "<p>" & inline(text.join("\n"), rollable) & "</p>\n"
  result.add sectionEnd()
