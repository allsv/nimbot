## Registers the slash commands for every server and for personal
## installs. With DISCORD_GUILD set, that server's own copies of the
## commands are removed too, so they do not show twice there.

import std/json
import nimdice

proc commandsPayload*(): string =
  ## Every command, each with one required `dice` text option that offers
  ## hints while typing; usable in servers, DMs and group DMs.
  var cmds = newJArray()
  for c in Commands:
    cmds.add %*{"name": c.name, "type": 1, "description": c.desc,
                "integration_types": [0, 1], "contexts": [0, 1, 2],
                "options": [{"type": 3, "name": "dice", "required": true,
                             "autocomplete": true,
                             "description": "Dice to roll, like 2d6+3"}]}
  $cmds

proc registerRoutes*(app, guild: string): seq[(string, string)] =
  ## The bulk-overwrite requests, in order: (path, body).
  result.add ("/applications/" & app & "/commands", commandsPayload())
  if guild.len > 0:
    result.add ("/applications/" & app & "/guilds/" & guild & "/commands",
                "[]")

when isMainModule:
  import std/[httpclient, os]
  import discordapi
  let guild = getEnv("DISCORD_GUILD")
  let routes = registerRoutes(appId(), guild)
  let done = discord(HttpPut, routes[0][0], routes[0][1])
  echo "registered ", parseJson(done).len, " commands for every server"
  if routes.len > 1:
    discard discord(HttpPut, routes[1][0], routes[1][1])
    echo "removed server ", guild, "'s own copies"
