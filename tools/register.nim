## Registers the slash commands. Needs DISCORD_APP_ID and DISCORD_TOKEN;
## with DISCORD_GUILD set they go to that one server, where they show up at
## once, instead of every server.

import std/json
import nimdice

proc commandsPayload*(): string =
  ## Every command, each with one required `dice` text option.
  var cmds = newJArray()
  for c in Commands:
    cmds.add %*{"name": c.name, "type": 1, "description": c.desc,
                "options": [{"type": 3, "name": "dice", "required": true,
                             "description": "Dice to roll, like 2d6+3"}]}
  $cmds

when isMainModule:
  import std/[httpclient, os]
  import discordapi
  let app = appId()
  let guild = getEnv("DISCORD_GUILD")
  let scope = if guild.len > 0: "/guilds/" & guild else: ""
  let done = discord(HttpPut, "/applications/" & app & scope & "/commands",
                     commandsPayload())
  echo "registered ", parseJson(done).len, " commands",
       (if guild.len > 0: " on server " & guild else: " globally")
