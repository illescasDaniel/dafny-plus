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

  // Fewer are no protection, and more take so long that a hash which somebody else wrote could keep the program busy.
  predicate IsPossible(rounds: nat) { 1000 <= rounds <= 10_000_000 }

  const SaltSize := 16
  const HashSize := 32
  const Name := "$pbkdf2-sha512$i="

  // Another one each time, also for the same password: only Check can tell what belongs together.
  method Hash(password: string, rounds: nat := Rounds) returns (hash: string)
    requires IsPossible(rounds)
    ensures Check(password, Some(hash))
  {
    var salt := Random.Bytes(SaltSize);
    hash := HashWith(password, salt, rounds);
    RightIsRight(password, salt, rounds);
  }

  // The same with a salt that you bring: 16 random bytes, new ones for each password. For plans, which have Plans.RandomBytes(16).
  function HashWith(password: string, salt: seq<uint8>, rounds: nat := Rounds): string
    requires IsPossible(rounds)
  { Name + Joined(rounds, salt, Derived(password, salt, rounds)) }

  // Whether this is the password. When there is no such user, ask with None: it takes as long, so the time does not tell who has an account.
  // `rounds` is only for that, when you call Hash with another number.
  predicate Check(password: string, hash: Option<string>, rounds: nat := Rounds)
    requires IsPossible(rounds)
  {
    match hash
    case None => IsRight(password, Nobody(rounds))
    case Some(text) => match Parts(text) case Some(kept) => IsRight(password, if IsPossible(kept.rounds) then kept else Nobody(rounds)) case None => IsRight(password, Nobody(rounds))
  }

  // What no password has: the key of a password has 32 bytes.
  function Nobody(rounds: nat): Kept { Kept(rounds, seq(SaltSize, _ => 0), []) }

  // Whether a hash was made with fewer rounds than now. Then, when the password was right, make a new one: only at that moment you have the password.
  predicate IsOld(hash: string, rounds: nat := Rounds) { match Parts(hash) case Some(parts) => parts.rounds < rounds case None => true }

  // ---------------------------------------------------------------- how

  datatype Kept = Kept(rounds: nat, salt: seq<uint8>, key: seq<uint8>)

  function Derived(password: string, salt: seq<uint8>, rounds: nat): seq<uint8>
    requires IsPossible(rounds)
  { Crypto.Pbkdf2(Crypto.Sha512, Utf8.Encode(password), salt, rounds, HashSize) }

  opaque predicate IsRight(password: string, kept: Kept) { IsPossible(kept.rounds) && Same.SameSecret(Derived(password, kept.salt, kept.rounds), kept.key) }

  lemma NobodyIsRight(password: string, rounds: nat)
    ensures !IsRight(password, Nobody(rounds))
  { reveal IsRight; }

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
    requires IsPossible(rounds)
    ensures Check(password, Some(HashWith(password, salt, rounds)))
  {
    hide *;
    reveal Check, IsRight, IsPossible, HashWith;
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
