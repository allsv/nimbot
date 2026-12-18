## Seed from the operating system, for native front ends only.

import std/[monotimes, sysrand]
import rng

proc osSeed*(): uint64 =
  ## 64 bits from the OS random source, or the clock if that fails.
  try:
    for b in urandom(8): result = (result shl 8) or uint64(b)
  except OSError:
    var t = uint64(getMonoTime().ticks)
    result = splitMix64(t)
