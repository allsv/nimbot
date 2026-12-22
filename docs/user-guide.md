# nimbot user guide

nimbot is a dice roller for Discord. The commands are set up for generic rolls, and [Nimble](https://nimblerpg.com/) TTRPG system - both rules-as-written and with home rules used at my table.

## Adding nimbot

Use the install link: [click](https://discord.com/oauth2/authorize?client_id=1584604505171955764).

- **Add to a server** registers the commands for anyone in a server that you have Manage Server permissions in.
- **Add to my apps** registers the commands for your account. You can then
  use them in any server/DMs/group chats. 

## Commands

| Command | Rules |
|---|---|
| `/roll` | System-agnostic |
| `/nimroll` (also `/nroll`, `/vroll`) | Nimble, with the homebrew rules below |
| `/nimraw` (also `/nraw`) | Nimble RAW |

Every command has a `dice` field. Commands have typing hints to help with the roll grammar.

Each result has a **Roll again** button, allowing anyone to roll the exact command again. 

## Reading a result

```
[dice]                         preview of rolled dice using Dicier font glyphs
Total 18                       result of the roll
★ CRIT                         Crit and Miss badges, if applicable
2d6 adv vic · [6, 4, 2, 4, 4]  the rolled command and results of rolls in text format
[Roll again]
```

- Dropped dice are drawn struck through. A rerolled die is replaced by its new roll.
- Dice previews and coloured bar on the output element are colour-coded by the result (red for lowest roll on the die, purple for highest roll on the die, blue for passing a check in `vs TARGET` rolls, orange for failing a check in `vs TARGET` rolls).

## Dice notation

### Dice and numbers

| notation | description|
|---|---|
| `d20` | a single twenty-sided die |
| `3d6` | three six-sided dice, summed up |
| `d%` or `d100` | a percentile roll: a tens die and a units die |
| `dF` | a Fate die: -1, 0 or +1 |
| `d3`, `d5` | a d6 or d10 halved, rounding up |
| `d44`, `d66`, `d88` | two dice read as tens and units, like 3 and 5 for 35 |
| `d7`, `d34`, any size | a die with that many sides |

You can combine dice and numbers with typical math operators `+`, `-`, `*`, `/`, and brackets:
`2d6-3`, `(d8+2)*2`, `4d6+1d4`. Rounds down on division.

### Modifiers

Modifiers are added after the die, with no space:
`4d6dl`, `2d20k`, `3d6e`.

| Modifier | Description | Example |
|---|---|---|
| `k` (or `kh`) | keep highest; add a number to keep `N` highest | `2d20k`, `4d6k3` |
| `kl` | keep lowest; add a number to keep `N` lowest | `2d20kl` |
| `dl` | drop lowest; add a number to drop `N` lowest| `4d6dl` |
| `dh` | drop highest; add a number to drop `N` highest | `3d6dh` |
| `e` (or `!`) | explode: roll again on the highest face, or on `N` and over with `eN` | `3d6e`, `d10e9` |
| `ec` (or `!!`) | explode into the same die, adding to it | `d6ec` |
| `r` | reroll once on a 1, or on `N` and under with `rN` | `2d6r`, `d10r2` |
| `rr` | reroll until above 1, or above `N` with `rrN` | `d6rr2` |
| `sN` (or `>=N`) | count the occurrences of dice showing `N` or more instead of summing them | `6d10s8` |
| `fN` | with `s`, subtract the dice showing `N` or less | `6d10s8f1` |

### After the roll

Rolling against a DC, repeating the roll and adding labels can be done with additional flags:

| Term | Description | Example |
|---|---|---|
| `vs N` | compare the total with a target: PASS or FAIL | `d20+5 vs 15` |
| `xN` | roll the entire command N times | `4d6dl x6` |
| `[text]` | a label, after a die or at the end | `2d6[fire] + 1d4[cold]` |

## Nimble rolls

`/nimroll` and `/nimraw` are designed for rolls typical for a [Nimble](https://nimblerpg.com/) game.

- **Checks:** a d20 is interpreted as a check by default. Nat 20s and Nat 1s are highlighted.
- **Attacks:** every other die is interpreted as an attack. They can crit or miss.
- **d20 as damage:** you can force the interpreter to treat a d20 as a damage die by starting the roll with `atk`:  `/nimraw atk 2d20`. 

### Modifiers

Modifiers are added after the dice with a space. Advantage and disadvantage can also
go straight after a die, to apply to that die only: `2d6adv + d4`.

| Modifier | Description |
|---|---|
| `adv`, `adv2`, `adv3` | advantage, double advantage, triple advantage|
| `dis`, `dis2`, `dis3` | disadvantage, double disadvantage, triple disadvantage |
| `vic` | vicious: each crit rolls an extra die |
| `nocrit` | this attack cannot crit |
| `nomiss` | this attack cannot miss |
| `open` | after "Create an opening" move |
| `atk` | used to force d20s to be read as damage (added before the dice) |

Advantage and disadvantage cancel level for level: `adv2 dis` is one level
of advantage. When not manually assigned, advantage goes to the d20 check,
or to the first damage die when there is no check (e.g. `2d6+2d4 adv` would give advantage on the d6 roll). 

### Rules as written (`/nimraw`)

- The leftmost die is the **Primary Die**.
- With a 1 on the Primary Die the attack **misses**: total set to 0.
- With the highest face on the Primary Die the attack **crits**: it rolls again and adds to the result.
- `open` moves the Primary Die one face up, typically avoiding any misses.

### Homebrew (`/nimroll`, `/nroll`, `/vroll`)

- **Every** die crits and thus explodes.
- Each 1 on the dice in the initial roll is left out of the total; a 1 rolled
  by a crit is still added up.
- `open` makes rolled 1s count.

## Plain rolls (`/roll`)

`/roll` applies no game rules. Colour coding for highest possible die face is still applied, but it's only a visual aid.

## Limits

These exist only to stop runaway rolls that could hang the system:

- at most 1,000 dice in one term and 1,000,000 sides on any given die;
- at most 10,000 dice in a whole roll, explosions and rerolls included;
- at most 100 repeats with `x`;
- up to 100 characters on labels.

Rolls that could never stop, like `d6e1` or `d6rr6`, will be refused by the bot. 
A single roll displays up to its first 40 dice (first 10 when used in repeat rolls). Rest are only added up for the total.

## Errors

A roll nimbot cannot read will show an error visible only to you, pointing you to the problem in the command.

```
2d
  ^
expected a number of sides after 'd'
```

## Your data

The dice roller is stateless, and does not store your rolls, your name or your server.
Each roll is worked out when you send the command and answered at once.

## Credits

Dice faces from the [Dicier](https://speakthesky.itch.io/typeface-dicier) typeface by Speak the Sky, licensed CC BY 4.0
(recoloured and rasterised). Crit and miss colours from the [birdcolors](https://github.com/bentonelli/birdcolors)
palettes by bentonelli.