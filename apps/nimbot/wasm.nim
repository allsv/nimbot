## The bot as a WebAssembly module for the Cloudflare Worker. The host
## calls `_initialize` and `NimMain` once, seeds once, then per request
## writes the input into `nimbotInput` and reads `nimbotReply`.

import nimdice
import bot

var
  rng: Rng
  input, output: string

proc nimbotSeed(lo, hi: uint32) {.exportc, dynlib.} =
  ## One seed per Worker instance, from the host's crypto random source.
  rng = initRng(uint64(hi) shl 32 or uint64(lo))

proc nimbotInput(n: int32): pointer {.exportc, dynlib.} =
  ## Room for `n` bytes of UTF-8 input, which the host writes into.
  input.setLen(n)
  if n > 0: input[0].addr else: nil

proc nimbotReply(): cstring {.exportc, dynlib.} =
  ## The interaction response JSON for the current input; valid until the
  ## next call.
  output = reply(input, rng)
  output.cstring
