import std/[strutils, unittest]
import pixie
import nimdice/[faces, message]
import ../apps/nimbot/emojis
import ../apps/enby/theme
import ../tools/[bake, emoji]

test "emoji names read for screen readers":
  check emojiName("d20-17", dsNeutral) == "d20_17"
  check emojiName("d6-6", dsPositive) == "d6_6_crit"
  check emojiName("d6-1", dsNegative) == "d6_1_miss"
  check emojiName("d10t-00", dsDropped) == "d10t_00_drop"

test "every face and state is a valid emoji name within the budget":
  for f in allFaces():
    for s in DieState:
      let n = emojiName(f.key, s)
      check n.len in 2..32
      check n.allCharsInSet({'a'..'z', '0'..'9', '_'})
  check allFaces().len * 4 <= 2000

proc face(): Image =
  ## A square frame around a bar, drawn in white like the baked faces.
  result = newImage(128, 128)
  let ctx = newContext(result)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  ctx.fillRect(rect(10, 10, 108, 108))
  ctx.clearRect(rect(18, 18, 92, 92))
  ctx.fillRect(rect(60, 40, 8, 48))

const Kept = [dsNeutral, dsPositive, dsNegative]

test "kept dice are bright on discord's dark themes":
  for s in Kept:
    check contrast(StateColours[s], rgbx(0x31, 0x33, 0x38, 255)) >= 4.0
    check contrast(StateColours[s], DieEdge) >= 4.5  # the number on the die

test "dropped dice are far dimmer than kept ones":
  check contrast(StateColours[dsNeutral], StateColours[dsDropped]) >= 4.5
  check contrast(StateColours[dsDropped], rgbx(255, 255, 255, 255)) >= 4.5

test "kept dice are solid, with a dark number and a dark edge":
  for s in Kept:
    let img = emojiImage(face(), s)
    check img.width == 128 and img.height == 128
    check img[14, 64] == StateColours[s]  # the frame
    check img[40, 64] == StateColours[s]  # inside it
    check img[64, 64] == DieEdge          # the number
    check img[7, 64] == DieEdge           # around the die
    check img[1, 64].a == 0

test "dropped dice are hollow and cut through, with no edge":
  let img = emojiImage(face(), dsDropped)
  check img[14, 64] == StateColours[dsDropped]
  check img[40, 64].a == 0
  check img[7, 64].a == 0
  check img[64, 80] == StateColours[dsDropped]
  check img[64, 64].a == 0  # the cut runs corner to corner

test "every face keeps its number":
  let font = loadDicier("assets/fonts/Dicier-Round-Heavy.otf")
  for f in allFaces():
    if f.key.startsWith("shape-") or f.key == "df-blank": continue
    let img = emojiImage(font.bakeFace(f, 128), dsNeutral)
    var dark: array[2, int]  # left and right, so no digit goes missing
    for y in 32 ..< 96:
      for x in 32 ..< 96:
        if img[x, y] == DieEdge: inc dark[ord(x >= 64)]
    checkpoint f.key & ": " & $dark
    check min(dark) > 60

test "pass and fail colours read on both Discord themes":
  for c in [Pass, Fail]:
    check contrast(c, rgbx(0x31, 0x33, 0x38, 255)) >= 3.0
    check contrast(c, rgbx(255, 255, 255, 255)) >= 3.0
