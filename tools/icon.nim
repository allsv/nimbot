## Turns enby's icon into a Windows resource, so the exe shows it.

import std/[os, osproc, strutils]
import pixie

func le32(n: int): string =
  for i in 0 .. 3: result.add char((n shr (8 * i)) and 0xFF)

proc icoFile*(icon: Image, sizes: openArray[int]): string =
  ## An .ico holding the icon at each size, stored as PNG (Windows Vista
  ## and later read that).
  var pngs: seq[string]
  for s in sizes: pngs.add icon.resize(s, s).encodeImage(PngFormat)
  result = "\0\0\1\0" & char(sizes.len) & "\0"
  var offset = 6 + 16 * sizes.len
  for i, s in sizes:
    let side = char(if s >= 256: 0 else: s)  # 256 is written as 0
    # width, height, no palette, reserved, 1 plane, 32 bits per pixel
    result.add side & side & "\0\0\1\0\32\0" & le32(pngs[i].len) & le32(offset)
    offset += pngs[i].len
  for png in pngs: result.add png

proc windres(): string =
  ## MinGW's resource compiler, on PATH or next to gcc.
  result = findExe("windres")
  if result.len == 0 and findExe("gcc").len > 0:
    result = findExe("gcc").parentDir / "windres.exe"
  if result.len == 0 or not fileExists(result):
    result = getHomeDir() / ".choosenim/toolchains/mingw64/bin/windres.exe"

when isMainModule:
  createDir("bin")
  let ico = absolutePath("bin/enby.ico").replace('\\', '/')
  writeFile(ico, icoFile(readImage("assets/brand/enby-app-icon.png"),
                         [16, 24, 32, 48, 64, 256]))
  writeFile("bin/enby.rc", "1 ICON \"" & ico & "\"\n")
  let code = execCmd(quoteShell(windres()) &
                     " bin/enby.rc -O coff -o bin/enby.res")
  if code != 0: quit "windres could not build the icon resource"
