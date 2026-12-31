// Plus.Passwords: what a database keeps in place of a password. A slow hash with a salt of its own for each, so nobody who reads the table can use it,
// and trying many passwords takes long.
//
//   var hash := Passwords.Hash("correct horse battery staple");      // "$pbkdf2-sha512$i=210000$...$...", to be kept
//   if Passwords.Check(typed, user.hash) { ... }
module Plus.Passwords {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Base64
  import Crypto
  import Format
  import Same = Hash
  import Parse
  import Random
  import Text
  import Utf8

  // As OWASP advises for PBKDF2 with SHA-512: some 0.1 s.
  const Rounds := 210_000

  const SaltSize := 16
  const HashSize := 32
  const Name := "$pbkdf2-sha512$i="

  // Another one each time, also for the same password: only Check can tell what belongs together.
  method Hash(password: string, rounds: nat := Rounds) returns (hash: string)
    requires 0 < rounds <= 100_000_000
    ensures Check(password, Some(hash))
  {
    var salt := Random.Bytes(SaltSize);
    hash := HashWith(password, salt, rounds);
    RightIsRight(password, salt, rounds);
  }

  // The same with a salt that you bring: 16 random bytes, new ones for each password. For plans, which have Plans.RandomBytes(16).
  function HashWith(password: string, salt: seq<uint8>, rounds: nat := Rounds): string
    requires 0 < rounds <= 100_000_000
  { Name + Joined(rounds, salt, Derived(password, salt, rounds)) }

  // Whether this is the password. When there is no such user, ask with None: it takes as long, so the time does not tell who has an account.
  predicate Check(password: string, hash: Option<string>) {
    match hash
    case None => Check_(password, Nobody) && false
    case Some(text) => Check_(password, text)
  }

  // A hash that no password has.
  const Nobody := Name + "210000$AAAAAAAAAAAAAAAAAAAAAA$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

  // Whether a hash was made with fewer rounds than now. Then, when the password was right, make a new one: only at that moment you have the password.
  predicate IsOld(hash: string, rounds: nat := Rounds) { match Parts(hash) case Some(parts) => parts.rounds < rounds case None => true }

  // ---------------------------------------------------------------- how

  datatype Kept = Kept(rounds: nat, salt: seq<uint8>, key: seq<uint8>)

  function Derived(password: string, salt: seq<uint8>, rounds: nat): seq<uint8>
    requires 0 < rounds <= 100_000_000
  { Crypto.Pbkdf2(Crypto.Sha512, Utf8.Encode(password), salt, rounds, HashSize) }

  opaque predicate Check_(password: string, hash: string) {
    match Parts(hash)
    case None => false
    case Some(parts) => 0 < parts.rounds <= 100_000_000 && Same.SameSecret(Derived(password, parts.salt, parts.rounds), parts.key)
  }

  function Joined(rounds: nat, salt: seq<uint8>, key: seq<uint8>): string { Format.Nat(rounds) + ("$" + (Base64.ForUrl(salt) + ("$" + Base64.ForUrl(key)))) }

  opaque function Parts(hash: string): Option<Kept> {
    if !(Name <= hash) then None
    else
      var parts := Text.Split(hash[|Name|..], '$');
      if |parts| != 3 then None
      else
        match (Parse.Nat(parts[0]), Base64.FromUrl(parts[1]), Base64.FromUrl(parts[2]))
        case (Success(rounds), Success(salt), Success(key)) => Some(Kept(rounds, salt, key))
        case _ => None
  }

  // ---------------------------------------------------------------- proofs

  lemma RightIsRight(password: string, salt: seq<uint8>, rounds: nat)
    requires 0 < rounds <= 100_000_000
    ensures Check(password, Some(HashWith(password, salt, rounds)))
  {
    hide *;
    reveal Check, Check_, HashWith;
    PartsOfHash(rounds, salt, Derived(password, salt, rounds));
  }

  lemma PartsOfHash(rounds: nat, salt: seq<uint8>, key: seq<uint8>)
    ensures Parts(Name + Joined(rounds, salt, key)) == Some(Kept(rounds, salt, key))
  {
    hide *;
    reveal Parts;
    var a, b, c := Format.Nat(rounds), Base64.ForUrl(salt), Base64.ForUrl(key);
    var rest := Joined(rounds, salt, key);
    assert rest == a + ("$" + (b + ("$" + c))) by { reveal Joined; }
    assert Name <= Name + rest && (Name + rest)[|Name|..] == rest;
    ThreeParts(a, b, c) by {
      Base64.ForUrlIsPlain(salt); Base64.ForUrlIsPlain(key); DigitsAreNoDollar(rounds);
      reveal Base64.IsForUrl;
    }
    Format.ParseNat(rounds);
    Base64.ReadWrite(salt);
    Base64.ReadWrite(key);
  }

  lemma DigitsAreNoDollar(n: nat)
    ensures '$' !in Format.Nat(n)
  { Format.ParseNat(n); }

  lemma ThreeParts(a: string, b: string, c: string)
    requires '$' !in a && '$' !in b && '$' !in c
    ensures Text.Split(a + ("$" + (b + ("$" + c))), '$') == [a, b, c]
  {
    Text.SplitAtFirstSeparator(a, '$', b + ("$" + c), Text.IsChar('$'));
    Text.SplitAtFirstSeparator(b, '$', c, Text.IsChar('$'));
    Text.SplitWithoutSeparator(c, Text.IsChar('$'));
    assert a + ("$" + (b + ("$" + c))) == a + ['$'] + (b + ("$" + c));
    assert b + ("$" + c) == b + ['$'] + c;
  }
}
