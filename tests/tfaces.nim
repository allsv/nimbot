import std/[sequtils, unittest]
import nimdice/[ast, dice, faces]

test "standard faces":
  check faceFor(20, 17) == (true, FaceSpec(key: "d20-17", code: "17_ON_D20",
    features: @["liga", "calt", "dlig", "kern"], frame: ""))
  check faceFor(6, 6)[1].key == "d6-6"

test "placeholders reuse real faces in range and compose above it":
  check faceFor(7, 5)[1].key == "d12-5"
  check faceFor(7, 5)[1].frame == ""
  check faceFor(19, 15)[1].frame == "D12"
  check faceFor(34, 34)[1].frame == "D20"
  check faceFor(34, 34)[1].key == "d20-34"
  check faceFor(1000, 120)[0] == false

test "d100, coin and fudge":
  check faceFor(10, 4, tens = true)[1].code == "40"
  check faceFor(10, 10, tens = true)[1].code == "00"
  check faceFor(2, 1)[1].frame == "COIN"
  let pct = DieRoll(value: 57, faces: @[5, 7], sides: 100)
  check faceSpecsFor(pct, dkPercent).mapIt(it[1].key) == @["d10t-50", "d10-7"]
  let zero = DieRoll(value: 100, faces: @[10, 10], sides: 100)
  check faceSpecsFor(zero, dkPercent).mapIt(it[1].key) == @["d10t-00", "d10-0"]
  let fudge = DieRoll(value: 1, faces: @[6], sides: 6)
  check faceSpecsFor(fudge, dkFudge)[0][1].key == "df-plus"
  let half = DieRoll(value: 3, faces: @[5], sides: 3)
  check faceSpecsFor(half, dkHalf)[0][1].key == "d6-5"

test "catalogue":
  let all = allFaces()
  # standard 72, d% units 0, d12 13-19, d20 21-99, fudge, tray shapes
  check all.len == 72 + 1 + 7 + 79 + 3 + 6
  check all.mapIt(it.key).deduplicate.len == all.len
