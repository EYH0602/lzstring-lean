/-
Port of `_compress`/`_decompress` from `lz-string` (https://github.com/pieroxy/lz-string).
SPDX-FileCopyrightText: 2013 Pieroxy <pieroxy@pieroxy.net>
SPDX-License-Identifier: MIT
-/

import Lean
import LZString.Utf16

namespace LZString

/-- The mutable state of the reference `_compress`, threaded through the loops. -/
private structure CompressState where
  dict : Std.HashMap Utf16 Nat
  toCreate : Std.HashMap Utf16 Unit
  w : Utf16
  enlargeIn : Nat
  dictSize : Nat
  numBits : Nat
  data : Utf16
  val : Nat
  pos : Nat

/-- Emits `count` bits of `v`, least significant first, flushing one character every `bitsPerChar`.
The arithmetic is `data_val = (data_val << 1) | (value & 1)` and `value = value >> 1` spelled
without the bit operators, which `Nat` does not carry instances for. -/
private def writeBits (bitsPerChar : Nat) (getChar : Nat → UInt16) (count v : Nat)
    (s : CompressState) : CompressState :=
  ((List.foldl (fun (acc : CompressState × Nat) (_ : Nat) =>
      let (s, v) := acc
      let val := s.val * 2 + v % 2
      let s :=
        if s.pos == bitsPerChar - 1 then
          { s with pos := 0, val := 0, data := s.data.push (getChar val) }
        else
          { s with pos := s.pos + 1, val }
      (s, v / 2)) (s, v) (List.range count)).1)

/-- `enlargeIn--; if (enlargeIn == 0) { enlargeIn = 2^numBits; numBits++ }`. -/
private def decEnlargeIn (s : CompressState) : CompressState :=
  let s := { s with enlargeIn := s.enlargeIn - 1 }
  if s.enlargeIn == 0 then
    { s with enlargeIn := 2 ^ s.numBits, numBits := s.numBits + 1 }
  else
    s

/-- Emits the code for `w`: an inline literal while `w` is a character seen for the first time,
after that its dictionary index. -/
private def emitCode (bitsPerChar : Nat) (getChar : Nat → UInt16) (s : CompressState) : CompressState :=
  let s :=
    if s.toCreate.contains s.w then
      let head := (Utf16.codeAt s.w 0).toNat
      let s :=
        if head < 256 then
          writeBits bitsPerChar getChar 8 head (writeBits bitsPerChar getChar s.numBits 0 s)
        else
          writeBits bitsPerChar getChar 16 head (writeBits bitsPerChar getChar s.numBits 1 s)
      -- A freshly seen character is charged two slots: the reference decrements here and again
      -- below, which is what keeps `numBits` widening in step with the reference.
      let s := decEnlargeIn s
      { s with toCreate := s.toCreate.erase s.w }
    else
      writeBits bitsPerChar getChar s.numBits (s.dict.get? s.w |>.getD 0) s
  decEnlargeIn s

/-- One input character of the reference loop. -/
private def step (bitsPerChar : Nat) (getChar : Nat → UInt16) (s : CompressState) (c : UInt16)
    : CompressState :=
  let c : Utf16 := #[c]
  let s :=
    if s.dict.contains c then
      s
    else
      { s with dict := s.dict.insert c s.dictSize
             , toCreate := s.toCreate.insert c ()
             , dictSize := s.dictSize + 1 }
  let wc := s.w ++ c
  if s.dict.contains wc then
    { s with w := wc }
  else
    let s := emitCode bitsPerChar getChar s
    { s with dict := s.dict.insert wc s.dictSize
           , dictSize := s.dictSize + 1
           , w := c }

/-- The reference `_compress`: LZW over UTF-16 code units, packed `bitsPerChar` bits at a time
through `getChar`. -/
def compressCore (input : Utf16) (bitsPerChar : Nat) (getChar : Nat → UInt16) : Utf16 :=
  let s0 : CompressState :=
    { dict := (Std.HashMap.emptyWithCapacity : Std.HashMap Utf16 Nat)
      toCreate := (Std.HashMap.emptyWithCapacity : Std.HashMap Utf16 Unit)
      w := #[]
      enlargeIn := 2
      dictSize := 3
      numBits := 2
      data := #[]
      val := 0
      pos := 0 }
  let s := List.foldl (step bitsPerChar getChar) s0 input.toList
  let s := if s.w.isEmpty then s else emitCode bitsPerChar getChar s
  -- End of stream: `value = 2` spread over `numBits` bits.
  let s := writeBits bitsPerChar getChar s.numBits 2 s
  -- The reference then flushes with a `do..while` that stops at the first character it emits, i.e.
  -- after the `bitsPerChar - pos` zero bits still missing from the current one.
  (writeBits bitsPerChar getChar (bitsPerChar - s.pos) 0 s).data

/-- The bit reader of the reference `_decompress`: `val` is the current character, `pos` the bit
still to read in it, `index` the next character. -/
private structure Reader where
  val : Nat
  pos : Nat
  index : Nat

/-- Reads `count` bits, least significant first, pulling the next character whenever the current one
is exhausted. `pos` is always a power of two, so `data.val & data.position` is the division below. -/
private def readBits (count : Nat) (resetValue : Nat) (getVal : Nat → Nat) (r : Reader) :
    Nat × Reader :=
  List.foldl (fun (acc : Nat × Reader) (k : Nat) =>
      let (bits, r) := acc
      let bit := (r.val / r.pos) % 2
      let pos := r.pos / 2
      let (pos, val, index) :=
        if pos == 0 then (resetValue, getVal r.index, r.index + 1) else (pos, r.val, r.index)
      (bits + bit * 2 ^ k, { val, pos, index })) (0, r) (List.range count)

/-- The state of the reference `_decompress` loop. `entries` is the dictionary, so `entries.size`
is the reference's `dictSize`. -/
private structure DecompressState where
  r : Reader
  entries : Array Utf16
  result : Utf16
  enlargeIn : Nat
  numBits : Nat
  w : Utf16

/-- `if (enlargeIn == 0) { enlargeIn = 2^numBits; numBits++ }`, without the decrement the reference
performs separately. -/
private def bumpEnlargeIn (s : DecompressState) : DecompressState :=
  if s.enlargeIn == 0 then
    { s with enlargeIn := 2 ^ s.numBits, numBits := s.numBits + 1 }
  else
    s

/-- Appends `entry` to the output and `w + entry[0]` to the dictionary. -/
private def addEntry (entry : Utf16) (s : DecompressState) : DecompressState :=
  { s with result := s.result ++ entry
         , entries := s.entries ++ #[s.w ++ entry.take 1]
         , enlargeIn := s.enlargeIn - 1
         , w := entry }

/-- The outer loop of the reference `_decompress`. `fuel` only bounds the recursion: the loop itself
stops once the reader is past `length`, which takes at least one character per three bits read, so
the fuel every caller passes is far more than enough. -/
private def decompressLoop (resetValue : Nat) (getVal : Nat → Nat) (length : Nat) (fuel : Nat)
    (s : DecompressState) : Option Utf16 :=
  match fuel with
  | 0 => none
  | fuel + 1 =>
    if s.r.index > length then
      some #[]
    else
      let (c, r) := readBits s.numBits resetValue getVal s.r
      let s := { s with r }
      if c == 2 then
        some s.result
      else
        let (c, s) :=
          if c == 0 then
            let (bits, r) := readBits 8 resetValue getVal s.r
            let idx := s.entries.size
            (idx, { s with r := r
                         , entries := s.entries.push #[bits.toUInt16]
                         , enlargeIn := s.enlargeIn - 1 })
          else if c == 1 then
            let (bits, r) := readBits 16 resetValue getVal s.r
            let idx := s.entries.size
            (idx, { s with r := r
                         , entries := s.entries.push #[bits.toUInt16]
                         , enlargeIn := s.enlargeIn - 1 })
          else
            (c, s)
        let s := bumpEnlargeIn s
        -- `if (dictionary[c]) … else if (c === dictSize) … else return null`. `entries` never holds
        -- an empty entry, so being in range is the reference's truthiness test.
        let entry? : Option Utf16 :=
          if c < s.entries.size then
            some (s.entries.getD c #[])
          else if c == s.entries.size then
            some (s.w ++ s.w.take 1)
          else
            none
        match entry? with
        | none => none
        | some entry =>
            decompressLoop resetValue getVal length fuel (bumpEnlargeIn (addEntry entry s))

/-- The reference `_decompress(length, resetValue, getNextValue)`. `none` models the `null` the
reference reports for a corrupt stream; the decoded payload is UTF-16 code units. -/
def decompressCore (data : Utf16) (resetValue : Nat) (getVal : Nat → Nat) : Option Utf16 :=
  let fuel := (data.size + 2) * (resetValue + 2) + 8
  let init (bits : Nat) (r : Reader) : DecompressState :=
    let c : Utf16 := #[bits.toUInt16]
    -- `dictionary[0..2]` holds the strings "0", "1" and "2" in the reference. Nothing reads them:
    -- the switch below intercepts those three indexes.
    { r := r
      entries := #[#[48], #[49], #[50], c]
      result := c
      enlargeIn := 4
      numBits := 3
      w := c }
  let (kind, r) := readBits 2 resetValue getVal { val := getVal 0, pos := resetValue, index := 1 }
  match kind with
  | 0 =>
      let (bits, r) := readBits 8 resetValue getVal r
      decompressLoop resetValue getVal data.size fuel (init bits r)
  | 1 =>
      let (bits, r) := readBits 16 resetValue getVal r
      decompressLoop resetValue getVal data.size fuel (init bits r)
  | 2 => some #[]
  -- The reference throws "No character found" here.
  | _ => none
