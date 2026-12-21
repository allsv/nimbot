// The Worker against signed requests shaped like Discord's.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { makeHandler } from "./handler.js";

const wasm = new WebAssembly.Module(
  fs.readFileSync(new URL("./nimbot.wasm", import.meta.url)));
const keys = await crypto.subtle.generateKey(
  { name: "Ed25519" }, true, ["sign", "verify"]);
const hex = (b) => Buffer.from(b).toString("hex");
const env = {
  DISCORD_PUBLIC_KEY: hex(await crypto.subtle.exportKey("raw", keys.publicKey)),
};
const worker = makeHandler(wasm);

async function send(body, { signature, omit = false } = {}) {
  const text = JSON.stringify(body);
  const timestamp = "1766300000";
  const headers = { "X-Signature-Timestamp": timestamp };
  if (!omit) {
    const signed = await crypto.subtle.sign("Ed25519", keys.privateKey,
      new TextEncoder().encode(timestamp + text));
    headers["X-Signature-Ed25519"] = signature ?? hex(signed);
  }
  return worker.fetch(
    new Request("https://nimbot.test/", { method: "POST", headers, body: text }),
    env);
}

test("ping gets a pong", async () => {
  const res = await send({ type: 1 });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { type: 1 });
});

test("review focus: unsigned or badly signed requests get 401", async () => {
  assert.equal((await send({ type: 1 }, { omit: true })).status, 401);
  assert.equal((await send({ type: 1 }, { signature: "zz".repeat(64) })).status, 401);
  assert.equal((await send({ type: 1 }, { signature: "ab" })).status, 401);
  assert.equal((await send({ type: 1 }, { signature: "00".repeat(64) })).status, 401);
});

test("a slash command gets the roll", async () => {
  const res = await send({ type: 2, data: { name: "nimroll",
    options: [{ name: "dice", type: 3, value: "2d6 adv" }] } });
  assert.equal(res.status, 200);
  const reply = await res.json();
  assert.equal(reply.type, 4);
  assert.equal(reply.data.flags, 32768);
  const box = reply.data.components[0];
  assert.equal(box.components.at(-1).components[0].custom_id,
               "roll:/nimroll 2d6 adv");
});

test("roll again runs the command in its id", async () => {
  const res = await send({ type: 3, data: { custom_id: "roll:/roll d20" } });
  assert.equal(res.status, 200);
  const reply = await res.json();
  assert.equal(reply.data.flags, 32768);
  // the dice heading and the total share the first text component
  assert.match(reply.data.components[0].components[0].content,
               /^# .+\n## Total \d+/);
});

test("unknown interaction types get 400", async () => {
  assert.equal((await send({ type: 99 })).status, 400);
});

test("a missing public key says so instead of crashing", async () => {
  const text = JSON.stringify({ type: 1 });
  const res = await worker.fetch(new Request("https://nimbot.test/", {
    method: "POST", body: text,
    headers: { "X-Signature-Ed25519": "00".repeat(64), "X-Signature-Timestamp": "1" },
  }), {});
  assert.equal(res.status, 500);
  assert.equal(await res.text(), "DISCORD_PUBLIC_KEY is not set");
});

test("autocomplete gets hints for the focused field", async () => {
  const res = await send({ type: 4, data: { name: "nimroll",
    options: [{ name: "dice", type: 3, value: "2d6 a", focused: true }] } });
  assert.equal(res.status, 200);
  const reply = await res.json();
  assert.equal(reply.type, 8);
  assert.ok(reply.data.choices.some((c) => c.value === "2d6 adv"));
});

test("review focus: autocomplete without options still answers", async () => {
  const res = await send({ type: 4, data: { name: "roll" } });
  assert.equal(res.status, 200);
  assert.equal((await res.json()).type, 8);
});

test("review focus: a command from a DM, with no server, is answered", async () => {
  const res = await send({ type: 2, user: { id: "1" },
    data: { name: "roll", options: [{ name: "dice", type: 3, value: "d20" }] } });
  assert.equal(res.status, 200);
  assert.equal((await res.json()).data.flags, 32768);
});
