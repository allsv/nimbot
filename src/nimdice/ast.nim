## Parsed roll: the syntax tree, limits and the error type shared by the
## parser and the evaluator.

import syntax

const
  MaxDicePerTerm* = 1_000
  MaxSides* = 1_000_000
  MaxDicePerRoll* = 10_000
  MaxRepeat* = 100
  MaxLabel* = 100

type
  Num* = int64  ## every roll value; `int` is 32-bit on wasm32

  Profile* = enum
    prNone, prHomebrew, prBook

  DieKind* = enum
    dkStd      ## any NdS not covered below
    dkFudge    ## dF: one d6, 1-2 -> -1, 3-4 -> 0, 5-6 -> +1
    dkPercent  ## d% and d100: tens d10 plus units d10
    dkHalf     ## d3 on a d6, d5 on a d10, halved rounding up
    dkDigits   ## d44, d66, d88: left die tens, right die ones

  Modifier* = object
    kind*: ModKind
    arg*: int
    hasArg*: bool

  NodeKind* = enum
    nkNum, nkDice, nkAdd, nkSub, nkMul, nkDiv, nkNeg

  Node* = ref object
    pos*: int
    case kind*: NodeKind
    of nkNum:
      num*: Num
    of nkDice:
      count*, sides*: int
      die*: DieKind
      mods*: seq[Modifier]
      adv*, dis*: int  ## advantage levels glued to this die
      label*: string
    of nkAdd, nkSub, nkMul, nkDiv:
      lhs*, rhs*: Node
    of nkNeg:
      operand*: Node

  Roll* = object
    expr*: Node
    profile*: Profile
    words*: set[WordKind]
    target*: Num
    hasTarget*: bool
    repeat*: int
    adv*, dis*: int  ## advantage levels for the whole roll
    label*: string

  DiceError* = object
    msg*: string
    pos*: int

  Res*[T] = object
    case ok*: bool
    of true: val*: T
    of false: err*: DiceError

func success*[T](val: T): Res[T] = Res[T](ok: true, val: val)

func failure*[T](msg: string, pos: int): Res[T] =
  Res[T](ok: false, err: DiceError(msg: msg, pos: pos))
