import std/[math, unittest]
import nimdice/rng

test "splitmix64 reference":
  var s = 0'u64
  check splitMix64(s) == 0xE220A8397B1DCDAF'u64
  check splitMix64(s) == 0x6E789E6AA1B965F4'u64
  check splitMix64(s) == 0x06C45D188009454F'u64

test "xoroshiro128++ reference from state (1, 2)":
  var r = initRngState(1, 2)
  check r.next == 0x60001'u64
  check r.next == 0x260C000660007'u64
  check r.next == 0x180ACC04718606D3'u64
  check r.next == 0x9E226D35036FC4C7'u64

test "seeding through splitmix64":
  var r = initRng(42)
  check r.next == 0xE88AF6CAEF1D3C23'u64
  check r.next == 0x54A303B2A5A54931'u64

test "rolls stay in range":
  var r = initRng(7)
  for sides in [1, 2, 3, 6, 7, 20, 100, 1_000_000]:
    for _ in 1..10_000:
      check r.roll(sides) in 1..sides

test "rolls are fair (chi-squared, p = 0.001)":
  # critical values for df = sides - 1
  const cases = [(2, 10.83), (4, 16.27), (6, 20.52), (8, 24.32),
                 (10, 27.88), (12, 31.26), (20, 43.82), (100, 148.23)]
  var r = initRng(42)
  for (sides, critical) in cases:
    let n = sides * 10_000
    var counts = newSeq[int](sides)
    for _ in 1..n: inc counts[r.roll(sides) - 1]
    let expected = n / sides
    var chi = 0.0
    for c in counts: chi += (c.float - expected) ^ 2 / expected
    check chi < critical
