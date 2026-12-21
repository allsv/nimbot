## A rendered `Message` as a Discord interaction response in Components V2.

import std/[json, tables, unicode]
import nimdice/message
import emojis

const
  ComponentsV2 = 1 shl 15
  Ephemeral = 1 shl 6
  MaxText = 4000  # Discord's limit across all text in one message
  CountRoom = " +10000 more".len
  # The accent bar matches enby's outcome colours (apps/enby/theme.nim).
  AccentColour: array[Accent, int] = [0, 0xA970CB, 0xFF3D3F, 0x5D96D6,
                                      0xC88352]

func diceLine(b: Block, ids: Table[string, string], room: int): string =
  ## The dice as emojis, or as numbers when a face has no emoji. Dice that
  ## would pass `room` characters join the "+N more" count.
  var more = b.more
  for i, d in b.dice:
    let name = emojiName(d.face, d.state)
    let id = if d.face.len > 0: ids.getOrDefault(name) else: ""
    let piece = if id.len > 0: "<:" & name & ":" & id & ">"
                else: "`" & d.text & "`"
    if result.len + 1 + piece.len + CountRoom > room:
      more += b.dice.len - i
      break
    if result.len > 0: result.add ' '
    result.add piece
  if more > 0:
    if result.len > 0: result.add ' '
    result.add "+" & $more & " more"

func toResponse*(m: Message, ids: Table[string, string],
                 ephemeral = false): string =
  ## The whole interaction response: one container holding the dice, the
  ## text, dividers and the buttons. A dice line and the text after it
  ## share one text component; the dice line is a heading, so its emojis
  ## show large.
  var textLen, diceLines = 0
  for b in m.blocks:
    case b.kind
    of bkText: textLen += b.markdown.runeLen
    of bkDice: inc diceLines
    else: discard
  let room = if diceLines == 0: 0
             else: (MaxText - textLen) div diceLines - "# \n".len
  var inner = newJArray()
  var i = 0
  while i < m.blocks.len:
    let b = m.blocks[i]
    case b.kind
    of bkDice:
      var content = "# " & diceLine(b, ids, room)
      if i + 1 < m.blocks.len and m.blocks[i + 1].kind == bkText:
        inc i
        content.add "\n" & m.blocks[i].markdown
      inner.add %*{"type": 10, "content": content}
    of bkText:
      inner.add %*{"type": 10, "content": b.markdown}
    of bkSeparator:
      inner.add %*{"type": 14}
    of bkButtons:
      var row = newJArray()
      for (label, customId) in b.buttons:
        row.add %*{"type": 2, "style": 2, "label": label,
                   "custom_id": customId}
      inner.add %*{"type": 1, "components": row}
    inc i
  let box = %*{"type": 17, "components": inner}
  if m.accent != acNeutral: box["accent_color"] = %AccentColour[m.accent]
  let flags = ComponentsV2 or (if ephemeral: Ephemeral else: 0)
  $(%*{"type": 4, "data": {"flags": flags, "components": [box]}})
