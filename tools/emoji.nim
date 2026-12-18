## Bakes the dice faces into Discord emojis: one image per face and state.

import std/[os, strutils]
import pixie
import nimdice/[faces, message]
import ../apps/nimbot/emojis

const
  # enby's hues, darkened until each has 3:1 contrast on Discord's dark
  # and light themes; dropped dice are also cut through.
  StateColours*: array[DieState, ColorRGBX] = [
    rgbx(0x90, 0x92, 0x94, 255),  # neutral
    rgbx(0x44, 0x8F, 0xBA, 255),  # positive
    rgbx(0xB5, 0x7D, 0x00, 255),  # negative
    rgbx(0x7C, 0x7E, 0x80, 255)]  # dropped
  Size = 128
  MaxBytes = 256 * 1024  # Discord's emoji size limit
  CutHalfWidth = 3

proc emojiImage*(face: Image, s: DieState): Image =
  ## The white face recoloured for `s`, `Size` pixels square.
  result = face.resize(Size, Size)
  let c = StateColours[s]
  for p in result.data.mitems:
    let a = p.a.uint32
    p = rgbx(uint8(c.r.uint32 * a div 255), uint8(c.g.uint32 * a div 255),
             uint8(c.b.uint32 * a div 255), p.a)
  if s == dsDropped:
    for y in 0 ..< Size:
      for x in max(0, y - CutHalfWidth) .. min(Size - 1, y + CutHalfWidth):
        result[x, y] = rgbx(0, 0, 0, 0)

proc bakeEmojis*(diceDir, outDir: string): int =
  ## Writes `<emoji name>.png` for every die face and state; returns the
  ## count. Tray silhouettes are not dice results, so they are skipped.
  createDir(outDir)
  for f in allFaces():
    if f.key.startsWith("shape-"): continue
    let face = readImage(diceDir / f.key & ".png")
    for s in DieState:
      let path = outDir / emojiName(f.key, s) & ".png"
      emojiImage(face, s).writeFile(path)
      doAssert getFileSize(path) < MaxBytes, path & " is too large"
      inc result

when isMainModule:
  import bake
  let diceDir = "assets/dice"
  if paramCount() >= 1 and paramStr(1) == "bake":
    if not dirExists(diceDir):
      discard bakeAll("assets/fonts/Dicier-Round-Heavy.otf", diceDir)
    echo bakeEmojis(diceDir, "bin/emoji"), " emojis"
  else:
    quit "usage: emoji bake"
