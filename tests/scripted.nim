## Test roller that returns queued faces in order.

type Scripted* = object
  values*: seq[int]

proc roll*(s: var Scripted, sides: int): int =
  doAssert s.values.len > 0, "scripted roller ran out of values"
  result = s.values[0]
  s.values.delete(0)
  doAssert result in 1..sides, "scripted value " & $result &
    " is not a face of a d" & $sides
