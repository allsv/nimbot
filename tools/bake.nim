## Bakes every die face in the catalogue to a white PNG with a
## transparent background. Usage: `bake <outDir>`.

import std/[os, strutils]
import harfnim, pixie
import nimdice/faces

const Fill = 0.9  # share of the image the face fills

proc readBytes(path: string): seq[uint8] =
  let s = readFile(path)
  result = newSeq[uint8](s.len)
  for i, c in s: result[i] = uint8(c)

proc loadDicier*(path: string): ShaperFont =
  newShaperFont(parseFont(readBytes(path)))

proc shape(font: ShaperFont, text: string,
           features: seq[string]): Buffer =
  result = newBuffer()
  result.pushStr(text)
  var fs: seq[Feature]
  for f in features: fs.add globalFeature(tagFromStr(f), 1)
  font.shape(result, fs)

proc addGlyph(path: Path, font: ShaperFont, gid: GlyphId, x, y: float32) =
  # Font units are y-up; pixie is y-down.
  discard font.drawGlyph(gid, proc(op: DrawOp) =
    template p(q: DrawPoint): Vec2 = vec2(x + q.x.float32, y - q.y.float32)
    case op.kind
    of moveTo: path.moveTo(p(op.to))
    of lineTo: path.lineTo(p(op.to))
    of quadraticTo: path.quadraticCurveTo(p(op.qCtrl), p(op.qTo))
    of cubicTo: path.bezierCurveTo(p(op.c1), p(op.c2), p(op.cTo))
    of closePath: path.closePath())

proc addText(path: Path, font: ShaperFont, text: string,
             features: seq[string], dx = 0.0'f32) =
  let buf = font.shape(text, features)
  var x = dx
  for i in 0 ..< buf.len:
    path.addGlyph(font, buf.info[i].asGlyph, x + buf.pos[i].xOffset.float32,
                  -buf.pos[i].yOffset.float32)
    x += buf.pos[i].xAdvance.float32

proc advance(font: ShaperFont, text: string, features: seq[string]): float32 =
  let buf = font.shape(text, features)
  for i in 0 ..< buf.len: result += buf.pos[i].xAdvance.float32

proc digitGlyph(font: ShaperFont, d: int, features: seq[string]): GlyphId =
  font.shape($d & "_ON_D20", features).info[0].asGlyph

proc glyphBounds(font: ShaperFont, gid: GlyphId): Rect =
  let p = newPath()
  p.addGlyph(font, gid, 0, 0)
  p.computeBounds()

proc addDigits(path: Path, font: ShaperFont, n: int, features: seq[string],
               shift: float32) =
  const Gap = 0.1  # space between the digits, as a share of a digit
  let tens = font.digitGlyph(n div 10, features)
  let ones = font.digitGlyph(n mod 10, features)
  let bt = font.glyphBounds(tens)
  let bo = font.glyphBounds(ones)
  let gap = bt.w * Gap
  let centre = (bt.x + bt.w / 2 + bo.x + bo.w / 2) / 2
  let left = centre - (bt.w + gap + bo.w) / 2
  path.addGlyph(font, tens, shift + left - bt.x, 0)
  path.addGlyph(font, ones, shift + left + bt.w + gap - bo.x, 0)

proc bakeFace*(font: ShaperFont, spec: FaceSpec, size: int): Image =
  ## One face, white, centred in a `size` x `size` transparent image.
  let path = newPath()
  if spec.frame.len == 0:
    path.addText(font, spec.code, spec.features)
  else:
    # The numeral of a d20 result face, re-centred on another frame.
    path.addText(font, spec.frame, spec.features)
    let shift = (font.advance(spec.frame, spec.features) -
                 font.advance("D20", spec.features)) / 2
    let n = parseInt(spec.code.split('_')[0])
    if n <= 20:
      let numeral = font.shape(spec.code, spec.features)
      path.addGlyph(font, numeral.info[0].asGlyph, shift, 0)
    else:
      # Dicier has numerals up to 20 only: set two digit glyphs side by side.
      path.addDigits(font, n, spec.features, shift)
  let b = path.computeBounds()
  let k = size.float32 * Fill / max(b.w, b.h)
  result = newImage(size, size)
  let ctx = newContext(result)
  ctx.fillStyle = rgba(255, 255, 255, 255)
  ctx.translate(vec2(size.float32 / 2, size.float32 / 2))
  ctx.scale(vec2(k, k))
  ctx.translate(vec2(-(b.x + b.w / 2), -(b.y + b.h / 2)))
  ctx.fill(path, NonZero)

proc bakeAll*(fontPath, outDir: string, size = 128): int =
  ## Writes every catalogue face to `outDir/<key>.png`; returns the count.
  let font = loadDicier(fontPath)
  createDir(outDir)
  for spec in allFaces():
    font.bakeFace(spec, size).writeFile(outDir / spec.key & ".png")
    inc result

when isMainModule:
  let outDir = if paramCount() >= 1: paramStr(1) else: "assets/dice"
  echo bakeAll("assets/fonts/Dicier-Round-Heavy.otf", outDir), " faces"
