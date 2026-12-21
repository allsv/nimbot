# Build settings for the Worker's WebAssembly (emscripten; see `nimble bot`).
# EMCC names emscripten's emcc when it is not on PATH.
let emcc = getEnv("EMCC", "emcc")
switch("path", thisDir() & "/../../src")
switch("cpu", "wasm32")
switch("os", "linux")
switch("cc", "clang")
switch("clang.exe", emcc)
switch("clang.linkerexe", emcc)
switch("define", "emscripten")
# Nim 2 turns threads on, which makes emscripten import shared memory.
switch("threads", "off")
switch("mm", "arc")
switch("exceptions", "goto")
switch("panics", "on")
switch("define", "useMalloc")
switch("define", "noSignalHandler")
switch("noMain", "on")
switch("passC", "-O3")
switch("passL", "-O3 -sSTANDALONE_WASM --no-entry " &
  "-sEXPORTED_FUNCTIONS=_nimbotReply,_nimbotInput,_nimbotSeed,_NimMain")
