/-
Port of `lz-string` (https://github.com/pieroxy/lz-string).
SPDX-FileCopyrightText: 2013 Pieroxy <pieroxy@pieroxy.net>
SPDX-License-Identifier: MIT
-/

namespace LZString

/-- The reference indexes its input with JavaScript's `charCodeAt`, so a payload is a sequence of
UTF-16 code units. Lean's `String` is UTF-8 and cannot hold a lone surrogate, which is why the
ported wire format is a code-unit array instead of a `String`. -/
abbrev Utf16 := Array UInt16

namespace Utf16

/-- A Lean `String` as JavaScript sees it, i.e. in `.length`/`charCodeAt` units. -/
def ofString (s : String) : Utf16 :=
  (s.toList.flatMap fun c =>
    let n := c.toNat
    if n < 0x10000 then
      [n.toUInt16]
    else
      let m := n - 0x10000
      [(0xD800 + m / 0x400).toUInt16, (0xDC00 + m % 0x400).toUInt16]).toArray

/-- `charCodeAt`. Reading past the end yields `0`: JavaScript yields `NaN` there and the reference
only ever masks that value with a bit, which makes it zero. -/
def codeAt (u : Utf16) (i : Nat) : UInt16 :=
  u.getD i 0

/-- Fails on a lone surrogate, which has no `Char` to decode into. -/
private def decode? : List UInt16 → Option (List Char)
  | [] => some []
  | x :: rest =>
    let n := x.toNat
    if n ≤ 0xD7FF then
      (decode? rest).map fun cs => Char.ofNat n :: cs
    else if 0xD800 ≤ n && n ≤ 0xDBFF then
      match rest with
      | y :: rest =>
        let m := y.toNat
        if 0xDC00 ≤ m && m ≤ 0xDFFF then
          (decode? rest).map fun cs =>
            Char.ofNat (0x10000 + (n - 0xD800) * 0x400 + (m - 0xDC00)) :: cs
        else
          none
      | [] => none
    else
      none

/-- Reads back a payload a ported decoder produced, as a Lean `String`. -/
def toString? (u : Utf16) : Option String :=
  (decode? u.toList).map String.ofList

end Utf16

end LZString
