// Plus.Codes: the six digits that change every 30 seconds in an authenticator app, as a second step after the password (TOTP, RFC 6238).
//
//   var secret := Random.Bytes(20);                                  // one for each user: keep it, sealed with Plus.Sealed
//   Codes.Address(secret, "Shop", "ana@example.com")                 // the text of the QR code that the app reads
//   Codes.StepOf(typed, secret, now, user.lastStep)                   // Some(step): right; keep the step, so no code is good twice
module Plus.Codes {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Crypto
  import Format
  import Url

  const Seconds := 30
  const Digits := 6

  // One for each user, random. The apps have 10 to 32 bytes; 20 is what RFC 4226 advises.
  type Secret = s: seq<uint8> | |s| >= 10 witness seq(20, _ => 0)

  // The step in which the code is good, when it is one of now, of the 30 seconds before or of those after: clocks differ. It has to be later than `last`, the step
  // of the code that was used before, or 0 if there was none. Keep the new one before you let anybody in, in the same transaction that has read the last one: otherwise two
  // could use the same code at the same moment. Allow only a few tries each minute: there are only a million codes.
  function StepOf(code: string, secret: Secret, now: int, last: nat): (r: Option<nat>)
    ensures r.Some? ==> r.value > last && code == CodeAt(secret, r.value)
  {
    var step := now / 1000 / Seconds;
    if step < 1 || |code| != Digits then None
    else if step - 1 > last && code == CodeAt(secret, step - 1) then Some(step - 1)
    else if step > last && code == CodeAt(secret, step) then Some(step)
    else if step + 1 > last && code == CodeAt(secret, step + 1) then Some(step + 1)
    else None
  }

  // As the app shows it.
  function CodeAt(secret: Secret, step: nat): string {
    var mac := Crypto.HmacSha1(secret, Eight(step, 8));
    if |mac| != 20 then ""
    else
      var at := (mac[19] % 16) as nat;
      var n := (((mac[at] % 128) as nat * 256 + mac[at + 1] as nat) * 256 + mac[at + 2] as nat) * 256 + mac[at + 3] as nat;
      Format.Fixed(n % 1_000_000, Digits)
  }

  function Eight(n: nat, count: nat): seq<uint8> { if count == 0 then [] else Eight(n / 256, count - 1) + [(n % 256) as uint8] }

  // "otpauth://totp/Shop:ana@example.com?secret=...&issuer=Shop"
  function Address(secret: Secret, service: string, user: string): string {
    "otpauth://totp/" + Url.PercentEncode(service) + ":" + Url.PercentEncode(user) + "?secret=" + Base32(secret) + "&issuer=" + Url.PercentEncode(service)
  }

  // RFC 4648 without = at the end: people can type it when they cannot scan the picture.
  function Base32(bytes: seq<uint8>): string {
    var count := (8 * |bytes| + 4) / 5;
    Letters(Number(bytes) * Two(5 * count - 8 * |bytes|), count)
  }

  function Letters(n: nat, count: nat): string { if count == 0 then "" else Letters(n / 32, count - 1) + ["ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"[n % 32]] }

  function Number(bytes: seq<uint8>): nat { if bytes == [] then 0 else Number(bytes[..|bytes| - 1]) * 256 + bytes[|bytes| - 1] as nat }

  function Two(n: nat): nat { if n == 0 then 1 else 2 * Two(n - 1) }
}
