## One interaction in, one response out: the bot's whole job, shared by the
## WASM entry and the tests.

import std/strutils
import nimdice
import components, emojiids

proc reply*[R](input: string, rng: var R): string =
  ## `input` is a slash line (`/nimroll 2d6 adv`) or a button id
  ## (`roll:/nimroll 2d6 adv`). Errors are shown only to whoever typed them.
  var line = input
  line.removePrefix("roll:")
  let m = runCommand(line, rng)
  toResponse(m, EmojiIds, ephemeral = m.isError)
