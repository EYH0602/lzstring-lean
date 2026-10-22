/-
Command-line front end for the lz-string port.

  lake exe lzstring_cli "<text>"          compress
  lake exe lzstring_cli -d "<payload>"    read one back
  lake env lean --run CLI.lean "<text>"   the same, interpreted, without `lake build`
-/

import LZString

open LZString

private def usage : String :=
  "usage: lake exe lzstring_cli [-d | --decompress] <text or payload>"

/-- Joins the remaining arguments, so `cli hello world` means the same as `cli "hello world"`. -/
private def text (args : List String) : String :=
  String.intercalate " " args

/-- Base64 first, since that is the payload the JavaScript `compressToBase64` produces. -/
private def showCompressed (t : String) : IO UInt32 := do
  IO.println s!"base64: {compressToBase64String t}"
  IO.println s!"uriSafe: {compressToEncodedURIComponentString t}"
  return 0

/-- Base64 and the URL-safe alphabet overlap on most payloads, so both are tried. -/
private def showDecompressed (payload : String) : IO UInt32 := do
  let plain? :=
    match decompressFromBase64String? payload with
    | some plain => some plain
    | none => decompressFromEncodedURIComponentString? payload
  match plain? with
  | some plain =>
      IO.println plain
      return 0
  | none =>
      IO.eprintln "not a valid lz-string payload"
      return 1

def main (args : List String) : IO UInt32 := do
  match args with
  | [] =>
      IO.println usage
      return 1
  | ["-h"] | ["--help"] =>
      IO.println usage
      return 0
  | ["-d", payload] | ["--decompress", payload] =>
      showDecompressed payload
  | args =>
      showCompressed (text args)
