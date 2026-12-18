## Edits the dice tray makes to the command line.

import std/strutils
import nimdice

func split(line: string): (string, seq[string], seq[string]) =
  ## (command, expression tokens, trailing Nimble words)
  var tokens = line.splitWhitespace
  if tokens.len == 0 or not tokens[0].startsWith("/"): return ("/roll", @[], @[])
  result[0] = tokens[0]
  var words: seq[string]
  while tokens.len > 1:
    let (found, _, n) = matchWord(tokens[^1], 0)
    if not found or n != tokens[^1].len: break
    words.insert(tokens.pop, 0)
  result[1] = tokens[1 .. ^1]
  result[2] = words

func join(command: string, expr, words: seq[string]): string =
  result = command
  for t in expr & words: result.add " " & t

func addDie*(line: string, sides: int): string =
  ## Adds one die: bumps the count when the last term is the same die.
  let (command, expr, words) = split(line)
  var tokens = expr
  if tokens.len > 0:
    let last = tokens[^1]
    let d = last.find('d')
    if d >= 0 and last[d + 1 .. ^1] == $sides and
        last[0 ..< d].allCharsInSet(Digits):
      let count = if d == 0: 1 else: parseInt(last[0 ..< d])
      tokens[^1] = $(count + 1) & "d" & $sides
      return join(command, tokens, words)
    tokens.add "+"
  tokens.add "d" & $sides
  join(command, tokens, words)

func toggleWord*(line, word: string): string =
  ## Adds `word` at the end, or removes it when it is already there.
  let (command, expr, words) = split(line)
  var ws = words
  let i = ws.find(word)
  if i >= 0: ws.delete(i) else: ws.add word
  join(command, expr, ws)

func setCommand*(line, name: string): string =
  ## Swaps the command, keeping what follows it.
  let rest = line.strip
  let space = rest.find(' ')
  if rest.len == 0 or not rest.startsWith("/"): return "/" & name & " "
  "/" & name & (if space < 0: " " else: rest[space .. ^1])
