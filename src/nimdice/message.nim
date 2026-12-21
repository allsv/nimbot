## A rendered result, shared by the bot and enby: a small mirror of the
## Discord Components V2 subset they both draw.

type
  Accent* = enum
    acNeutral, acCrit, acMiss, acPass, acFail

  DieState* = enum
    dsNeutral, dsPositive, dsNegative, dsDropped

  DieView* = object
    face*: string   ## baked image key; "" when there is no image
    text*: string   ## the face as a number, for chips and screen readers
    state*: DieState

  BlockKind* = enum
    bkDice, bkText, bkButtons, bkSeparator

  Block* = object
    kind*: BlockKind
    dice*: seq[DieView]
    more*: int                        ## dice left out of `dice`
    markdown*: string
    buttons*: seq[(string, string)]   ## (label, custom id)

  Message* = object
    accent*: Accent
    command*: string
    blocks*: seq[Block]
    isError*: bool  ## a typo or limit, shown only to whoever typed it
