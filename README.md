# lzstring-lean

A Lean 4 port of [`lz-string`](https://github.com/pieroxy/lz-string) by Pieroxy
(SPDX-License-Identifier: MIT). It is a faithful port of the reference algorithm and is
**wire-compatible** with the JavaScript implementation: payloads produced here decompress in
JavaScript and vice versa, including for characters outside the BMP.

## Layout

| Path | Contents |
| --- | --- |
| `LZString/Utf16.lean` | The wire format (`Utf16`, a UTF-16 code-unit array) and its conversions to/from Lean's UTF-8 `String`. |
| `LZString/Core.lean` | `_compress` / `_decompress`: LZW over code units, packed `bitsPerChar` bits at a time. |
| `LZString/Encoders.lean` | `compress`/`decompress` (raw 16-bit), Base64, `EncodedURIComponent`, UTF16. |
| `LZString/Golden.lean` | **Generated.** Reference payloads, recorded from the published JavaScript library. |
| `Main.lean` | Test runner: golden comparison in both directions, plus round-trips. |
| `CLI.lean` | `lake exe lzstring_cli`: text in, payload out, and the reverse. |
| `Demo.lean` | `#eval` examples for poking at the API interactively. |
| `_golden/` | Node generator for `LZString/Golden.lean`, with `lz-string` installed locally. |
| `_ref_lz-string/` | Clone of the reference repository, kept as the porting source. |

## Build and test

```
lake build
lake exe lzstring_test     # 176/176 checks passed, exit code 0 on success
node _golden/gen_golden.mjs   # regenerate the golden payloads (needs npm install in _golden)
```

## Command line

`lean` itself takes no arguments, so a script full of `#eval` is not how you feed it a value; the
port ships an executable instead.

```
lake exe lzstring_cli "hello world"              # base64 + uriSafe payloads
lake exe lzstring_cli -d "BYUwNmD2AEDukCcwBMg="  # read a payload back
lake env lean --run CLI.lean "hello world"       # the same, interpreted, no `lake build` needed
```

## API

The reference indexes its input with JavaScript's `charCodeAt`, so a payload is a sequence of
UTF-16 code units. Lean's `String` is UTF-8 and cannot hold a lone surrogate, so the primary API
works on `Utf16`:

```lean
open LZString

compress          : Utf16 → Utf16                  -- raw, 16 bits per character
decompress        : Utf16 → Option Utf16
compressToBase64  : Utf16 → Utf16
decompressFromBase64                  : Utf16 → Option Utf16
compressToEncodedURIComponent         : Utf16 → Utf16
decompressFromEncodedURIComponent     : Utf16 → Option Utf16
compressToUTF16   : Utf16 → Utf16
decompressFromUTF16                   : Utf16 → Option Utf16

Utf16.ofString    : String → Utf16
Utf16.toString?   : Utf16 → Option String          -- fails on a lone surrogate
```

`compressToBase64String` / `decompressFromBase64String?` (and the `EncodedURIComponent` pair)
cover the common case where the payload is ASCII.

## Deviations from the reference

- JavaScript returns `""` for a `null` argument and `null` for a corrupt stream. `null` arguments
  have no counterpart in a total language; `null` returns are `Option`'s `none`.
- The reference throws `No character found` on a stream whose first two bits are neither `0`, `1`
  nor `2`; this port returns `none`.
- `Uint8Array`, `custom` and the Node file helpers of the reference are out of scope.
- Bit operations are written as arithmetic (`v / 2`, `v % 2`, `val / pos % 2`) because `Nat` and
  `Int` carry no bit-operator instances in the bare core. `pos` is always a power of two, so
  `val / pos % 2` is exactly JavaScript's `(val & pos) > 0`.
