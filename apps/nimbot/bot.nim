## One interaction in, one response out: the bot's whole job, shared by the
## WASM entry and the tests.

import std/[json, strutils]
import nimdice
import components, emojiids

func autocomplete(line: string): string =
  ## Notation hints for `/command typed-text`, as an autocomplete response.
  let space = line.find(' ')
  let name = if space < 0: line else: line[0 ..< space]
  let typed = if space < 0: "" else: line[space + 1 .. ^1]
  var choices = newJArray()
  let (known, profile) = profileOf(name)
  if known:
    for h in hints(typed, profile):
      choices.add %*{"name": h.name, "value": h.value}
  $(%*{"type": 8, "data": {"choices": choices}})

proc reply*[R](input: string, rng: var R): string =
  ## `input` is a slash line (`/nimroll 2d6 adv`), a button id
  ## (`roll:/nimroll 2d6 adv`) or a field being typed
  ## (`auto:/nimroll 2d6 a`). Errors are shown only to whoever typed them.
  if input.startsWith("auto:"): return autocomplete(input["auto:".len .. ^1])
  var line = input
  line.removePrefix("roll:")
  let m = runCommand(line, rng)
  toResponse(m, EmojiIds, ephemeral = m.isError)
