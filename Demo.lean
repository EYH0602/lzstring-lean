/-
Interactive demos for the lz-string port.

Run them with `lake env lean Demo.lean`, or open this file in VS Code and read the `#eval`
results in the infoview.
-/

import LZString

open LZString

-- Text in, Base64 payload out. The JavaScript reference gives "IwamQ===" for the same input.
#eval compressToBase64String "1+1"

-- A Lean expression instead of a literal: `1+1` evaluates to the text "2".
#eval compressToBase64String (toString (1 + 1))

-- And the other way round.
#eval decompressFromBase64String? (compressToBase64String "1+1")

-- A payload produced by the JavaScript library decodes here unchanged.
#eval decompressFromBase64String? "IwamQ==="

-- URL-safe payload. The JavaScript reference gives "IwamQ" for the same input.
#eval compressToEncodedURIComponentString "1+1"

-- The raw wire format, i.e. the UTF-16 code units `charCodeAt` would show in JavaScript.
#eval compress (Utf16.ofString "1+1")

-- Compressing a piece of Lean source text exactly as typed. Note the quotes: the argument is a
-- `String`, so `#eval 1 + 1` below is eleven characters, not a computation.
#eval compressToBase64String "#eval 1 + 1"
#eval decompressFromBase64String? (compressToBase64String "#eval 1 + 1")
