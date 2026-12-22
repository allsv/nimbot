## enby's colours: Discord's dark gradient look plus the outcome palette.

import std/math
import chroma

const
  Background* = rgbx(0x1A, 0x13, 0x25, 255)
  Surface* = rgbx(0x26, 0x1E, 0x31, 255)
  Field* = rgbx(0x2E, 0x26, 0x3A, 255)
  Hover* = rgbx(0x5D, 0x5F, 0x68, 255)
  BackgroundLow* = rgbx(0x2A, 0x17, 0x3C, 255)  # bottom of the gradient
  CardBg* = rgbx(0x2B, 0x25, 0x33, 255)
  # Sampled from the owner's Discord client at 100% zoom.
  PickerBg* = rgbx(0x18, 0x18, 0x1A, 255)
  RowHi* = rgbx(0x1F, 0x1F, 0x21, 255)
  ChipBg* = rgbx(0x13, 0x12, 0x15, 255)
  ButtonBg* = rgbx(0x37, 0x2D, 0x40, 255)
  ButtonHover* = rgbx(0x4C, 0x40, 0x5A, 255)
  FieldHover* = rgbx(0x3C, 0x33, 0x4A, 255)
  MessageHover* = rgbx(8, 8, 8, 8)  # white at 3%, premultiplied
  LinkBlue* = rgbx(0x7C, 0xAC, 0xE7, 255)
  ConnectorC* = rgbx(0x5B, 0x54, 0x61, 255)
  CodeBg* = rgbx(0x1E, 0x1B, 0x24, 255)
  TagBg* = rgbx(0x1F, 0x2A, 0x3A, 255)
  PillOn* = rgbx(0x1F, 0x36, 0x4A, 255)
  DividerC* = rgbx(22, 22, 22, 22)  # white at 9%, premultiplied
  AppBadge* = rgbx(0x58, 0x65, 0xF2, 255)  # Discord's APP tag
  Text* = rgbx(0xDB, 0xDE, 0xE1, 255)
  Muted* = rgbx(0x94, 0x9B, 0xA4, 255)
  Neutral* = rgbx(0x4E, 0x50, 0x58, 255)
  # Lilac-breasted Roller lilac and Scarlet Macaw red (birdcolors): 3:1 on
  # Discord's dark and light themes and apart for every colour blindness.
  Positive* = rgbx(0xA9, 0x70, 0xCB, 255)
  Negative* = rgbx(0xFF, 0x3D, 0x3F, 255)
  # Plain passes and fails: Bluethroat blue and its orange, darkened.
  Pass* = rgbx(0x5D, 0x96, 0xD6, 255)
  Fail* = rgbx(0xC8, 0x83, 0x52, 255)
  Dropped* = rgbx(0x4D, 0x4E, 0x50, 89)  # text colour at 35%

func channel(c: uint8): float32 =
  let s = c.float32 / 255
  if s <= 0.03928: s / 12.92 else: pow((s + 0.055) / 1.055, 2.4)

func luminance(c: ColorRGBX): float32 =
  0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)

func contrast*(a, b: ColorRGBX): float32 =
  ## WCAG contrast ratio between two opaque colours.
  let (x, y) = (luminance(a), luminance(b))
  (max(x, y) + 0.05) / (min(x, y) + 0.05)
