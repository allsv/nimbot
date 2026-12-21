// Discord interactions in, Components V2 replies out; the rolling is Nim.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

const reply = (text, status = 200) =>
  new Response(text, { status, headers: { "Content-Type": "application/json" } });

function hexBytes(hex) {
  if (!/^(?:[0-9a-f]{2})+$/i.test(hex ?? "")) return null;
  return Uint8Array.from(hex.match(/../g), (h) => parseInt(h, 16));
}

// The Nim runtime only calls these on a crash, which fails the request.
const wasi = {
  fd_write: () => 0,
  fd_seek: () => 0,
  fd_close: () => 0,
  proc_exit: (code) => { throw new Error(`nimbot exited with ${code}`); },
};

export function makeHandler(module) {
  // Started when the Worker loads, so the first request does not pay for
  // it; seeding waits for that request, as Workers allow no random numbers
  // at startup. One instance and one seed per Worker instance.
  const nim = new WebAssembly.Instance(module, { wasi_snapshot_preview1: wasi }).exports;
  nim._initialize();
  nim.NimMain();
  let seeded = false;
  let key = null;

  function roll(line) {
    if (!seeded) {
      const seed = crypto.getRandomValues(new Uint32Array(2));
      nim.nimbotSeed(seed[0], seed[1]);
      seeded = true;
    }
    const bytes = encoder.encode(line);
    const at = nim.nimbotInput(bytes.length);
    new Uint8Array(nim.memory.buffer, at, bytes.length).set(bytes);
    const out = nim.nimbotReply();
    const memory = new Uint8Array(nim.memory.buffer);
    return decoder.decode(memory.subarray(out, memory.indexOf(0, out)));
  }

  async function signedByDiscord(request, body, env) {
    const signature = hexBytes(request.headers.get("X-Signature-Ed25519"));
    const timestamp = request.headers.get("X-Signature-Timestamp");
    if (!signature || signature.length !== 64 || !timestamp) return false;
    key ??= await crypto.subtle.importKey("raw", hexBytes(env.DISCORD_PUBLIC_KEY),
      { name: "Ed25519" }, false, ["verify"]);
    return crypto.subtle.verify("Ed25519", key, signature,
      encoder.encode(timestamp + body));
  }

  return {
    async fetch(request, env) {
      if (!env.DISCORD_PUBLIC_KEY) {
        return new Response("DISCORD_PUBLIC_KEY is not set", { status: 500 });
      }
      const body = await request.text();
      if (!(await signedByDiscord(request, body, env))) {
        return new Response("invalid request signature", { status: 401 });
      }
      const interaction = JSON.parse(body);
      switch (interaction.type) {
        case 1:  // Discord checking the endpoint
          return reply(JSON.stringify({ type: 1 }));
        case 2: {  // a slash command
          const dice = interaction.data.options
            ?.find((o) => o.name === "dice")?.value ?? "";
          return reply(roll(`/${interaction.data.name} ${dice}`));
        }
        case 3:  // a button
          return reply(roll(interaction.data.custom_id));
        case 4: {  // the dice field while it is typed
          const typed = interaction.data.options
            ?.find((o) => o.focused)?.value ?? "";
          return reply(roll(`auto:/${interaction.data.name} ${typed}`));
        }
        default:
          return new Response("unknown interaction type", { status: 400 });
      }
    },
  };
}
