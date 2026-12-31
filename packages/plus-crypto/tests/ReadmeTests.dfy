// What README.md shows.
module PlusCryptoReadme {
  import opened Std.Wrappers
  import Plus.Jwt
  import Plus.Passwords
  import Plus.Sealed

  method {:test} IsAsShown() {
    var password, typed, note, now := "correct horse", "correct horse", "The key is under the mat.", 1_800_000_000_000;
    var key := Sealed.NewKey();

    var hash := Passwords.Hash(password);                            // for the database; slow on purpose
    var isRight := Passwords.Check(typed, Some(hash));

    var kept := Sealed.SealText(key, note, about := "user 17");      // only the key opens it, and only for user 17
    var back := Sealed.OpenText(key, kept, about := "user 17");      // Some(note)

    var token := Jwt.SignWith(Jwt.Claims(subject := Some("17"), expires := Some(now + Jwt.Hour)), key);
    var claims := Jwt.Check(token, now, Jwt.Rules([Jwt.Known(Jwt.Shared(key))]));     // or Failure(Expired(...)), ...

    expect isRight && back == Some(note) && Sealed.OpenText(key, kept, about := "user 18") == None;
    expect claims.Success? && claims.value.subject == Some("17");
  }
}
