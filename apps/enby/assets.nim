## enby's fonts and images, built into the exe so it starts from any folder.
## `nimble enby` and `nimble test` bake the dice images before compiling.

import std/[os, strutils]
import nimdice/[faces, message]
import ../nimbot/emojis

const
  Root = currentSourcePath.parentDir.parentDir.parentDir
  RegularFont* = staticRead(Root / "assets/fonts/NotoSans-Regular.ttf")
  BoldFont* = staticRead(Root / "assets/fonts/NotoSans-Bold.ttf")
  ItalicFont* = staticRead(Root / "assets/fonts/NotoSans-Italic.ttf")
  AvatarPng* = staticRead(Root / "assets/brand/nimbot-avatar.png")
  IconPng* = staticRead(Root / "assets/brand/enby-app-icon.png")
  EmojiPngs*: seq[(string, string)] = block:
    ## (emoji name, png) for every die face and state, as the bot uploads.
    var pngs: seq[(string, string)]
    for f in allFaces():
      if f.key.startsWith("shape-"): continue
      for s in DieState:
        let name = emojiName(f.key, s)
        pngs.add (name, staticRead(Root / "bin/emoji" / name & ".png"))
    pngs
  ShapePngs*: seq[(int, string)] = block:
    ## The tray's die outlines, by sides.
    var pngs: seq[(int, string)]
    for sides in [4, 6, 8, 10, 12, 20]:
      pngs.add (sides, staticRead(Root / "assets/dice/shape-d" & $sides &
                                  ".png"))
    pngs
