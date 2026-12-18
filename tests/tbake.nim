import std/[os, unittest]
import pixie
import nimdice/faces
import ../tools/bake

const font = "assets/fonts/Dicier-Round-Heavy.otf"

proc opaque(img: Image): int =
  for p in img.data:
    if p.a > 0: inc result

test "faces render centred with clear corners":
  let shaper = loadDicier(font)
  for key in ["d20-17", "d12-17", "df-plus", "d10t-40", "d2-1", "shape-d6"]:
    var found = false
    for spec in allFaces():
      if spec.key == key:
        found = true
        let img = bakeFace(shaper, spec, 128)
        check img.width == 128 and img.height == 128
        check img.opaque > 500
        check img[0, 0].a == 0 and img[127, 127].a == 0
    check found

test "bakeAll writes every face":
  let dir = getTempDir() / "nimdice-bake-test"
  removeDir(dir)
  check bakeAll(font, dir, 32) == allFaces().len
  check fileExists(dir / "d20-34.png")

proc opaqueWidth(img: Image): int =
  var lo = img.width
  var hi = -1
  for y in 0 ..< img.height:
    for x in 0 ..< img.width:
      if img[x, y].a > 0:
        lo = min(lo, x)
        hi = max(hi, x)
  hi - lo + 1

test "two-digit placeholders sit inside one d20 frame":
  let shaper = loadDicier(font)
  var w17, w34: int
  for spec in allFaces():
    if spec.key == "d20-17": w17 = bakeFace(shaper, spec, 128).opaqueWidth
    if spec.key == "d20-34": w34 = bakeFace(shaper, spec, 128).opaqueWidth
  check abs(w34 - w17) <= 3
