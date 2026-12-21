// The Worker: wrangler compiles the .wasm import into a WebAssembly.Module.
import nimbot from "./nimbot.wasm";
import { makeHandler } from "./handler.js";

export default makeHandler(nimbot);
