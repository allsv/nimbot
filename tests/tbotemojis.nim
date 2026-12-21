import std/[strutils, unittest]
import pixie
import nimdice/[faces, message]
import ../apps/nimbot/emojis
import ../apps/enby/theme
import ../tools/emoji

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

test "every state reads on discord's dark and light themes":
  for s in DieState:
    check contrast(StateColours[s], rgbx(0x31, 0x33, 0x38, 255)) >= 3.0
    check contrast(StateColours[s], rgbx(255, 255, 255, 255)) >= 3.0

test "emoji images are tinted, and dropped dice are cut through":
  let face = newImage(64, 64)
  face.fill(rgbx(255, 255, 255, 255))
  for s in DieState:
    let img = emojiImage(face, s)
    check img.width == 128 and img.height == 128
    check img[20, 100] == StateColours[s]
  # the cut runs corner to corner, so the centre is clear only when dropped
  check emojiImage(face, dsDropped)[64, 64].a == 0
  check emojiImage(face, dsNeutral)[64, 64] == StateColours[dsNeutral]

test "crits are lilac and misses red, the same in enby and Discord":
  check StateColours[dsPositive] == rgbx(0xA9, 0x70, 0xCB, 255)
  check StateColours[dsNegative] == rgbx(0xFF, 0x3D, 0x3F, 255)
  check theme.Positive == StateColours[dsPositive]
  check theme.Negative == StateColours[dsNegative]

test "pass and fail colours read on both Discord themes":
  for c in [Pass, Fail]:
    check contrast(c, rgbx(0x31, 0x33, 0x38, 255)) >= 3.0
    check contrast(c, rgbx(255, 255, 255, 255)) >= 3.0
