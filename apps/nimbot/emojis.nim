## Discord emoji names for the baked dice faces, one per face and state.

import std/strutils
import nimdice/message

const Suffix: array[DieState, string] = ["", "_crit", "_miss", "_drop"]

func emojiName*(face: string, state: DieState): string =
  ## `d20-17` shown as a crit is `d20_17_crit`: names read aloud sensibly.
  face.replace('-', '_') & Suffix[state]
