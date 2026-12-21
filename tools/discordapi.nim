## Discord's REST API for the one-off tools. The bot token is never
## printed.

import std/[httpclient, json, os, strutils, terminal]

const Api = "https://discord.com/api/v10"

var token: string

proc appId*(): string =
  ## DISCORD_APP_ID, then the bot token: DISCORD_TOKEN, or asked for with
  ## hidden typing so it stays out of the shell's history.
  result = getEnv("DISCORD_APP_ID")
  if result.len == 0: quit "set DISCORD_APP_ID first (the Application ID)"
  token = getEnv("DISCORD_TOKEN")
  if token.len == 0: token = readPasswordFromStdin("Bot token (hidden): ")
  if token.len == 0: quit "no bot token given"

proc discord*(verb: HttpMethod, path: string, body = ""): string =
  ## The response body. Waits out rate limits; quits on any other error.
  let client = newHttpClient(headers = newHttpHeaders({
    "Authorization": "Bot " & token,
    "Content-Type": "application/json",
    "User-Agent": "DiscordBot (https://github.com/allsv/nimbot, 0.2.0)"}))
  defer: client.close()
  while true:
    let res = client.request(Api & path, verb, body)
    if res.code == Http429:
      let wait = parseJson(res.body)["retry_after"].getFloat
      if wait >= 1: echo "Discord asks to wait ", wait.formatFloat(ffDecimal, 1), " s"
      sleep(int(wait * 1000) + 100)
    elif res.code.is2xx:
      return res.body
    else:
      quit $verb & " " & path & ": " & res.status & "\n" & res.body
