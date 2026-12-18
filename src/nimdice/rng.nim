## xoroshiro128++ word generator with Lemire's unbiased range reduction.

type
  Rng* = object
    s0, s1: uint64
    spare: uint32
    hasSpare: bool

func rotl(x: uint64, k: int): uint64 {.inline.} =
  (x shl k) or (x shr (64 - k))

func splitMix64*(state: var uint64): uint64 =
  ## Advances `state` and returns the next SplitMix64 output.
  state += 0x9E3779B97F4A7C15'u64
  var z = state
  z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9'u64
  z = (z xor (z shr 27)) * 0x94D049BB133111EB'u64
  z xor (z shr 31)

func initRngState*(s0, s1: uint64): Rng =
  ## Raw state, for reference tests.
  Rng(s0: s0, s1: s1)

func initRng*(seed: uint64): Rng =
  ## Expands one 64-bit seed into a generator.
  var state = seed
  result = Rng(s0: splitMix64(state), s1: splitMix64(state))
  # An all-zero state would only ever produce zeros.
  if (result.s0 or result.s1) == 0: result.s0 = 1

func next*(r: var Rng): uint64 =
  ## Next 64-bit word (Blackman and Vigna 2019 parameters).
  let s0 = r.s0
  var s1 = r.s1
  result = rotl(s0 + s1, 17) + s0
  s1 = s1 xor s0
  r.s0 = rotl(s0, 49) xor s1 xor (s1 shl 21)
  r.s1 = rotl(s1, 28)

func next32(r: var Rng): uint32 {.inline.} =
  if r.hasSpare:
    r.hasSpare = false
    return r.spare
  let w = r.next
  r.spare = uint32(w shr 32)
  r.hasSpare = true
  uint32(w and 0xFFFF_FFFF'u64)

func roll*(r: var Rng, sides: int): int =
  ## Uniform integer in `1..sides`, for `1 <= sides <= 1_000_000`.
  let s = uint32(sides)
  var m = uint64(r.next32) * uint64(s)
  var l = uint32(m and 0xFFFF_FFFF'u64)
  if l < s:
    let t = (0'u32 - s) mod s
    while l < t:
      m = uint64(r.next32) * uint64(s)
      l = uint32(m and 0xFFFF_FFFF'u64)
  int(m shr 32) + 1
