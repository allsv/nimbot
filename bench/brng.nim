import std/[monotimes, random, strutils, times]
import nimdice/rng

const n = 10_000_000

template bench(name: string, body: untyped) =
  var sink = 0
  let t0 = getMonoTime()
  for _ in 1..n: sink += body
  let ns = (getMonoTime() - t0).inNanoseconds.float / n.float
  echo name, ": ", ns.formatFloat(ffDecimal, 2), " ns/roll (checksum ",
    sink, ")"

var r = initRng(42)
var s = initRand(42)
bench("nimdice d6"): r.roll(6)
bench("nimdice d20"): r.roll(20)
bench("std/random d6"): s.rand(1..6)
bench("std/random d20"): s.rand(1..20)
