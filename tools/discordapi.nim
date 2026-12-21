## Discord's REST API for the one-off tools. The token comes from
## DISCORD_TOKEN and is never printed.

import std/[httpclient, json, os]

const Api = "https://discord.com/api/v10"

proc appId*(): string =
  ## DISCORD_APP_ID, after checking both settings are there.
  result = getEnv("DISCORD_APP_ID")
  if result.len == 0 or getEnv("DISCORD_TOKEN").len == 0:
    quit "set DISCORD_APP_ID and DISCORD_TOKEN first"

proc discord*(verb: HttpMethod, path: string, body = ""): string =
  ## The response body. Waits out rate limits; quits on any other error.
  let client = newHttpClient(headers = newHttpHeaders({
    "Authorization": "Bot " & getEnv("DISCORD_TOKEN"),
    "Content-Type": "application/json",
    "User-Agent": "DiscordBot (https://github.com/allsv/nimbot, 0.2.0)"}))
  defer: client.close()
  while true:
    let res = client.request(Api & path, verb, body)
    if res.code == Http429:
      sleep(int(parseJson(res.body)["retry_after"].getFloat * 1000) + 100)
    elif res.code.is2xx:
      return res.body
    else:
      quit $verb & " " & path & ": " & res.status & "\n" & res.body
