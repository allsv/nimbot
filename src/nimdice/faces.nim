## Which baked Dicier image shows each physical die face.

import ast, dice

type
  FaceSpec* = object
    key*: string             ## image file stem, e.g. "d20-17"
    code*: string            ## Dicier text to shape
    features*: seq[string]   ## OpenType features to turn on
    frame*: string           ## frame code to compose the numeral onto

const
  Features = @["liga", "calt", "dlig", "kern"]
  RealDice = [4, 6, 8, 10, 12, 20]
  MaxPlaceholder = 99
  Shapes = [4, 6, 8, 10, 12, 20]

func spec(key, code: string, frame = "", extra: seq[string] = @[]): FaceSpec =
  FaceSpec(key: key, code: code, features: Features & extra, frame: frame)

func real(sides, face: int): FaceSpec =
  spec("d" & $sides & "-" & $face, $face & "_ON_D" & $sides)

func faceFor*(sides, face: int, tens = false): (bool, FaceSpec) =
  ## The image for one physical face; `false` when there is none.
  if tens:
    let v = face mod 10 * 10
    let code = if v == 0: "00" else: $v
    return (true, spec("d10t-" & code, code, extra = @["ss14"]))
  if face < 1: return
  if sides in RealDice:
    if face <= sides: result = (true, real(sides, face))
  elif sides == 2:
    if face <= 2:
      result = (true, spec("d2-" & $face, $face & "_ON_D20", "COIN"))
  elif face <= MaxPlaceholder:
    # Pretend dice: below 20 a d12 frame, above it a d20 frame; faces the
    # real die has use its real face.
    let frame = if sides < 20: 12 else: 20
    result =
      if face <= frame: (true, real(frame, face))
      else: (true, spec("d" & $frame & "-" & $face, $face & "_ON_D20",
                        "D" & $frame))

func fudgeFace(f: int): FaceSpec =
  case f
  of 1, 2: spec("df-minus", "MINUS")
  of 3, 4: spec("df-blank", "BLANK")
  else: spec("df-plus", "PLUS")

func faceSpecsFor*(d: DieRoll, die: DieKind): seq[(bool, FaceSpec)] =
  ## One entry per physical face in `d.faces`.
  case die
  of dkStd:
    for f in d.faces: result.add faceFor(d.sides, f)
  of dkHalf:
    for f in d.faces: result.add faceFor(d.sides * 2, f)
  of dkDigits:
    for f in d.faces: result.add faceFor(d.sides div 11, f)
  of dkFudge:
    for f in d.faces: result.add (true, fudgeFace(f))
  of dkPercent:
    result.add faceFor(10, d.faces[0], tens = true)
    let u = d.faces[1] mod 10
    result.add(if u == 0: (true, spec("d10-0", "0_ON_D10")) else: faceFor(10, u))

func allFaces*(): seq[FaceSpec] =
  ## Every face to bake, once each.
  for f in 1..2: result.add faceFor(2, f)[1]
  for s in RealDice:
    for f in 1..s: result.add real(s, f)
  for t in 0..9: result.add faceFor(10, t, tens = true)[1]
  result.add spec("d10-0", "0_ON_D10")
  for f in 13..19: result.add faceFor(19, f)[1]
  for f in 21..MaxPlaceholder: result.add faceFor(99, f)[1]
  for f in [1, 3, 5]: result.add fudgeFace(f)
  for s in Shapes: result.add spec("shape-d" & $s, "D" & $s)
