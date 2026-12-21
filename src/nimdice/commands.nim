## The slash commands and their rule profiles, shared by the bot and enby.

import std/strutils
import ast, eval, message, parser, render

type
  CommandSpec* = object
    name*: string
    profile*: Profile
    desc*: string

const
  Commands*: seq[CommandSpec] = @[
    CommandSpec(name: "roll", profile: prNone, desc: "Roll dice"),
    CommandSpec(name: "nimroll", profile: prHomebrew,
                desc: "Roll with homebrew Nimble rules"),
    CommandSpec(name: "vroll", profile: prHomebrew,
                desc: "Roll with homebrew Nimble rules"),
    CommandSpec(name: "nroll", profile: prHomebrew,
                desc: "Roll with homebrew Nimble rules"),
    CommandSpec(name: "nimraw", profile: prBook,
                desc: "Roll with Nimble rules as written"),
    CommandSpec(name: "nraw", profile: prBook,
                desc: "Roll with Nimble rules as written")]
  NotACommand = "Start with /roll, /nimroll or /nimraw"
  DiceOption* = "dice"
  DiceOptionDesc* = "Dice to roll, like 2d6+3"

func profileOf*(command: string): (bool, Profile) =
  ## The rules `/command` rolls with; `false` when there is no such command.
  for c in Commands:
    if command == "/" & c.name: return (true, c.profile)

proc runCommand*[R](line: string, rng: var R): Message =
  ## Runs `/<command> <notation>` and renders the result or the error.
  let text = line.strip
  let space = text.find(' ')
  let name = if space < 0: text else: text[0 ..< space]
  let notation = if space < 0: "" else: text[space + 1 .. ^1].strip
  let (known, profile) = profileOf(name)
  if not known:
    return renderError(name, text, DiceError(msg: NotACommand, pos: 0))
  let parsed = parseRoll(notation, profile)
  if not parsed.ok: return renderError(name, notation, parsed.err)
  let rolled = evaluate(parsed.val, rng)
  if not rolled.ok: return renderError(name, notation, rolled.err)
  renderRoll(name, parsed.val, rolled.val)
