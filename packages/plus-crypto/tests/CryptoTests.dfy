module PlusCryptoTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Base64
  import Plus.Clock
  import Plus.Codes
  import Plus.Crypto
  import Plus.Hash
  import Plus.Hex
  import Plus.Json
  import Plus.Jwt
  import Plus.Passwords
  import Plus.Random
  import Plus.Sealed
  import Plus.Signatures
  import Plus.Text
  import Plus.Utf8

  function Bytes(hex: string): seq<uint8> { Hex.ToBytes(hex).GetOr([]) }

  // ---------------------------------------------------------------- passwords

  method {:test} KeepsPasswords() {
    var one := Passwords.Hash("péché 🍑", 1000);
    var two := Passwords.Hash("péché 🍑", 1000);
    expect one != two && "$pbkdf2-sha512$i=1000$" <= one, one;
    expect Passwords.Check("péché 🍑", Some(one)) && !Passwords.Check("peche", Some(one)) && !Passwords.Check("", Some(one));
    expect !Passwords.Check("péché 🍑", None);
    expect Passwords.IsOld(one) && !Passwords.IsOld(one, 1000) && Passwords.IsOld("nonsense");
    var others := ["", "$", "$pbkdf2-sha512$i=0$AA$AA", "$pbkdf2-sha512$i=1000$AA", "$pbkdf2-sha512$i=99999999999$AA$AA", "$pbkdf2-sha512$i=1$AA$", one[..|one| - 1]];
    for i := 0 to |others| { expect !Passwords.Check("péché 🍑", Some(others[i])), others[i]; }
    // Nobody is as slow as somebody.
    var hash := Passwords.Hash("a", 200_000);
    var a := Clock.Monotonic();
    var isRight := Passwords.Check("b", Some(hash));
    var b := Clock.Monotonic();
    var isSomebody := Passwords.Check("b", None, 200_000) || Passwords.Check("b", Some("nonsense"), 200_000);
    var c := Clock.Monotonic();
    expect !isRight && !isSomebody && Clock.MillisecondsBetween(b, c) >= Clock.MillisecondsBetween(a, b) / 2;
  }

  // Of others: a fraction is no reason to refuse a token, and what is left of it never helps the token.
  method {:test} ReadsTimesOfOthers() {
    var secret := Secret();
    var rules := Jwt.Rules([Jwt.Known(Jwt.Shared(secret))], mustExpire := false, leeway := 0);
    var token := Signed("{\"alg\":\"HS256\"}", "{\"iat\":1700000000.123456,\"nbf\":1700000000.0001,\"exp\":1700000009.9999}", secret);
    expect Jwt.Check(token, 1700000001_000, rules).Success?;
    expect Jwt.Check(token, 1700000000_000, rules) == Failure(Jwt.TooEarly(1700000000_001));
    expect Jwt.Check(token, 1700000009_999, rules) == Failure(Jwt.Expired(1700000009_999));
    expect Jwt.Check(Signed("{\"alg\":\"HS256\"}", "{\"exp\":1e-999999999}", secret), 0, rules) == Failure(Jwt.Malformed);
    var long := Jwt.Check(Signed("{\"alg\":\"HS256\",\"kid\":\"" + seq(5000, _ => 'x') + "\"}", "{}", secret), 0, rules.(keys := [Jwt.Known(Jwt.Shared(secret), "a")]));
    expect long.Failure? && long.error.UnknownKey? && |long.error.id| == 100;
    var theirs := Jwt.RulesFor([Jwt.Known(Jwt.Shared(secret))], "https://them", "me");
    expect Jwt.Check(Signed("{\"alg\":\"HS256\"}", "{\"exp\":9}", secret), 0, theirs) == Failure(Jwt.WrongIssuer);
  }

  // RFC 7914 has these numbers of PBKDF2 with SHA-256; those with SHA-512 are what hashlib of Python makes.
  method {:test} DerivesKeys() {
    expect Hex.OfBytes(Crypto.Pbkdf2(Crypto.Sha256, Utf8.Encode("passwd"), Utf8.Encode("salt"), 1, 64))
      == "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783";
    expect Hex.OfBytes(Crypto.Pbkdf2(Crypto.Sha512, Utf8.Encode("password"), Utf8.Encode("salt"), 1000, 32)) == "afe6c5530785b6cc6b1c6453384731bd5ee432ee549fd42fb6695779ad8a1c5b";
  }

  // ---------------------------------------------------------------- sealed

  method {:test} Seals() {
    var key := Sealed.NewKey();
    expect Sealed.KeyOf(Sealed.TextOf(key)) == Success(key) && Sealed.KeyOf("short").Failure? && Sealed.KeyOf("AA").Failure?;
    var all: seq<seq<uint8>> := [[], [7], seq(100_000, i => (i % 251) as uint8)];
    for i := 0 to |all| {
      var made := Sealed.Seal(key, all[i], "user 17");
      expect |made| == |all[i]| + 45;
      expect Sealed.Open(key, made, "user 17") == Some(all[i]);
      expect Sealed.Open(key, made, "user 18") == None && Sealed.Open(key, made) == None;
      var other := Sealed.NewKey();
      expect Sealed.Open(other, made, "user 17") == None;
      if |made| < 100 { for k := 0 to |made| { expect Sealed.Open(key, made[k := if made[k] == 0 then 1 else 0], "user 17") == None; } }
      expect Sealed.Open(key, made[..|made| - 1], "user 17") == None && Sealed.Open(key, made + [0], "user 17") == None && Sealed.Open(key, []) == None;
    }
    var text := Sealed.SealText(key, "ñandú");
    expect Sealed.OpenText(key, text) == Some("ñandú");
  }

  // Test case 16 of the paper on GCM.
  method {:test} KnowsGcm() {
    var key, nonce := Bytes("feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308"), Bytes("cafebabefacedbaddecaf888");
    expect |key| == 32 && |nonce| == 12;
    var text := Bytes("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39");
    expect Hex.OfBytes(Crypto.GcmSeal(key, nonce, text, Bytes("feedfacedeadbeeffeedfacedeadbeefabaddad2")))
      == "522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f66276fc6ece0f4e1768cddf8853bb2d551b";
  }

  // ---------------------------------------------------------------- signatures

  method {:test} Signs() {
    var kinds := [Signatures.Es256, Signatures.Rs256];
    for i := 0 to |kinds| {
      var key := Signatures.NewKey(kinds[i]);
      var other := Signatures.NewKey(kinds[i]);
      var signature := Signatures.Sign(key, [1, 2, 3]);
      expect Signatures.IsSigned(key.publicKey, [1, 2, 3], signature) && !Signatures.IsSigned(key.publicKey, [1, 2, 4], signature) && !Signatures.IsSigned(other.publicKey, [1, 2, 3], signature);
      expect !Signatures.IsSigned(key.publicKey, [1, 2, 3], []) && !Signatures.IsSigned(key.publicKey, [1, 2, 3], signature[..|signature| - 1]);
      expect !Signatures.IsSigned(Signatures.PublicKey(kinds[1 - i], key.publicKey.der), [1, 2, 3], signature);
      var again := Signatures.PrivateKeyOf(key.pem);
      expect again == Success(key);
      expect Signatures.PublicKeyOf(key.pem) == Success(key.publicKey);
    }
  }

  // Made with openssl for this test, and used nowhere else.
  const EcPrivate := "-----BEGIN EC PRIVATE KEY-----\nMHcCAQEEIJCVI2rx52C4nrX8bQ38jg4akPaCFm5kyvs6ZIUkAWc4oAoGCCqGSM49\nAwEHoUQDQgAE2A3bnzAEjJp3s6HUIRErdpqdXz5IK9IvFjyTDt0zX3J+R4SQR2fe\nQgalPvAgjenr+4txVhy8ZUUxvcvOx90SxA==\n-----END EC PRIVATE KEY-----\n"
  const EcPublic := "-----BEGIN PUBLIC KEY-----\nMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE2A3bnzAEjJp3s6HUIRErdpqdXz5I\nK9IvFjyTDt0zX3J+R4SQR2feQgalPvAgjenr+4txVhy8ZUUxvcvOx90SxA==\n-----END PUBLIC KEY-----\n"
  const Small := "-----BEGIN PUBLIC KEY-----\nMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDBaXPWIvxpsH+OVvdDiEuLsSir\ndL4j48JF+0vOjl5RKk6iXFwOMqTWCoC/959OzvVmI1ZyKU1bsA3OKIlWDCJEQ6fl\n7bZISOiPMMxxzgvLg8Gg1gm/tRRSt4xoujgcVbDD2jlFwJW2UCxo9aD5V/JjGzni\nyH2stfsIHQgzaLA9vQIDAQAB\n-----END PUBLIC KEY-----\n"
  const OtherCurve := "-----BEGIN PUBLIC KEY-----\nMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEI2bfd0BWvX0JNwHgWyvLYUjMcVAgWpx5\n/oQ8rjsa2LgRnNFle98tYTTTsl0i30YhduJ9UfG5nznigMJTU8qLaLonG6jkFoK2\nYVZR8M3BhyoVSLLPMdWA8Dqqe3K4mSEU\n-----END PUBLIC KEY-----\n"

  method {:test} ReadsKeys() {
    var key :- expect Signatures.PrivateKeyOf(EcPrivate);
    var publicKey :- expect Signatures.PublicKeyOf(EcPublic);
    expect key.publicKey == publicKey && key.kind == Signatures.Es256;
    var bad := [EcPublic[..90], "", "hello", Small, OtherCurve, "-----BEGIN PUBLIC KEY-----\nAAAA\n-----END PUBLIC KEY-----", "-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----"];
    for i := 0 to |bad| { expect Signatures.PublicKeyOf(bad[i]) == Failure(Signatures.NotAKey), bad[i]; }
    expect Signatures.PrivateKeyOf(EcPublic) == Failure("this is only the public half of a key");
  }

  // ---------------------------------------------------------------- tokens

  const Now := 1_700_000_000_000

  method Secret() returns (secret: Jwt.Secret) { secret := Random.Bytes(32); }

  method {:test} ChecksTokens() {
    var secret := Secret();
    var claims := Jwt.Claims(Some("17"), Some(Now + Jwt.Hour), Some("https://me"), ["shop", "bank"], Some(Now), Some(Now), Some("a1"), [("role", Json.String("admin")), ("n", Json.Number(5, 0))]);
    var rules := Jwt.Rules([Jwt.Known(Jwt.Shared(secret))], Some("shop"), Some("https://me"));
    var token := Jwt.SignWith(claims, secret);
    expect Jwt.Check(token, Now, rules) == Success(claims), token;
    expect Jwt.Check(token, Now + Jwt.Hour + 59_999, rules).Success?;
    expect Jwt.Check(token, Now + Jwt.Hour + 60_000, rules) == Failure(Jwt.Expired(Now + Jwt.Hour));
    expect Jwt.Check(token, Now - 60_001, rules) == Failure(Jwt.TooEarly(Now));
    expect Jwt.Check(token, Now, rules.(audience := Some("other"))) == Failure(Jwt.WrongAudience);
    expect Jwt.Check(token, Now, rules.(audience := None)) == Failure(Jwt.WrongAudience);
    expect Jwt.Check(token, Now, rules.(issuer := Some("https://you"))) == Failure(Jwt.WrongIssuer);
    var other := Secret();
    expect Jwt.Check(token, Now, rules.(keys := [Jwt.Known(Jwt.Shared(other))])) == Failure(Jwt.WrongSignature);
    expect Jwt.Check(token, Now, rules.(keys := [Jwt.Known(Jwt.Shared(other)), Jwt.Known(Jwt.Shared(secret))])).Success?;
    expect Jwt.Check(token, Now, rules.(keys := [])) == Failure(Jwt.UnknownKey(""));
    var endless := Jwt.SignWith(Jwt.Claims(Some("17")), secret);
    var simple := Jwt.Rules([Jwt.Known(Jwt.Shared(secret))]);
    expect Jwt.Check(endless, Now, simple) == Failure(Jwt.NeverExpires) && Jwt.Check(endless, Now, simple.(mustExpire := false)) == Success(Jwt.Claims(Some("17")));
    var some := Text.Split(token, '.');
    var bad := ["", ".", "..", token + ".", token + "=", some[0] + "." + some[1], some[0] + "." + some[1] + ".", " " + token, Text.Repeat('a', 70_000)];
    for i := 0 to |bad| { expect Jwt.Check(bad[i], Now, rules).Failure?, bad[i]; }
  }

  function Signed(header: string, payload: string, secret: seq<uint8>): string {
    var text := Base64.ForUrl(Utf8.Encode(header)) + "." + Base64.ForUrl(Utf8.Encode(payload));
    text + "." + Base64.ForUrl(Hash.HmacSha256(secret, Utf8.Encode(text)))
  }

  function Raw(header: string, payload: string, secret: seq<uint8>): string {
    var text := Base64.ForUrl(Utf8.Encode(header)) + "." + Base64.ForUrl(Utf8.Encode(payload));
    text + "." + Base64.ForUrl(Crypto.HmacSha1(secret, Utf8.Encode(text)))
  }

  // What people have tried on other libraries.
  method {:test} IsNotFooled() {
    var secret := Secret();
    var key := Signatures.NewKey();
    var rules := Jwt.Rules([Jwt.Known(Jwt.Theirs(key.publicKey), "k1"), Jwt.Known(Jwt.Shared(secret), "k2")], mustExpire := false);
    var claims := Jwt.Claims(Some("17"));
    var signed_ := Jwt.Sign(claims, key, "k1");
    expect Jwt.Check(signed_, Now, rules) == Success(claims);
    // Without a signature.
    var none := Base64.ForUrl(Utf8.Encode("{\"alg\":\"none\"}")) + "." + Base64.ForUrl(Utf8.Encode("{\"sub\":\"1\"}")) + ".";
    expect Jwt.Check(none, Now, rules) == Failure(Jwt.WrongSignature);
    // With the text or the bytes of the public key as if it were a secret that both sides have.
    expect |key.publicKey.der| >= 32;
    var confused := Jwt.SignWith(claims, key.publicKey.der, "k1");
    expect Jwt.Check(confused, Now, rules) == Failure(Jwt.WrongSignature);
    // The right secret under the name of another key, and a key that nobody has.
    var renamed := Jwt.SignWith(claims, secret, "k1");
    expect Jwt.Check(renamed, Now, rules) == Failure(Jwt.WrongSignature);
    var unknown := Jwt.SignWith(claims, secret, "k3");
    expect Jwt.Check(unknown, Now, rules) == Failure(Jwt.UnknownKey("k3"));
    var fine := Jwt.SignWith(claims, secret, "k2");
    expect Jwt.Check(fine, Now, rules).Success?;
    // The payload of one with the signature of another.
    var a, b := Text.Split(fine, '.'), Text.Split(Jwt.SignWith(Jwt.Claims(Some("1")), secret, "k2"), '.');
    expect |a| == 3 && |b| == 3;
    expect Jwt.Check(b[0] + "." + b[1] + "." + a[2], Now, rules) == Failure(Jwt.WrongSignature);
    var critical := Raw("{\"alg\":\"HS256\",\"crit\":[\"b64\"],\"b64\":false}", "{}", secret);
    expect Jwt.Check(critical, Now, rules) == Failure(Jwt.Unsupported);
  }

  method {:test} TakesOnlyClearClaims() {
    var bad := ["[]", "{\"exp\":\"5\"}", "{\"sub\":5}", "{\"sub\":\"a\",\"sub\":\"b\"}", "{\"aud\":[1]}", "{\"exp\":1e99999999}", "{", "\"a\""];
    for i := 0 to |bad| { expect Jwt.ClaimsOf(Utf8.Encode(bad[i])) == None, bad[i]; }
    expect Jwt.ClaimsOf(Utf8.Encode("{\"exp\":1.5e3,\"aud\":\"x\"}")) == Some(Jwt.Claims(expires := Some(1_500_000), audience := ["x"]));
    expect Jwt.ClaimsOf([0xFF]) == None;
  }

  // The example of RFC 7515, A.1; and the keys of A.2 and A.3 as a key set.
  method {:test} ReadsTokensOfOthers() {
    var secret := Base64.FromUrl("AyM1SysPpbyDfgZld3umj1qzKObwVMkoqQ-EstJQLr_T-1qS0gZH75aKtMN3Yj0iPS4hcgUuTwjAzZr1Z9CAow").GetOr([]);
    expect |secret| >= 32;
    var token := "eyJ0eXAiOiJKV1QiLA0KICJhbGciOiJIUzI1NiJ9.eyJpc3MiOiJqb2UiLA0KICJleHAiOjEzMDA4MTkzODAsDQogImh0dHA6Ly9leGFtcGxlLmNvbS9pc19yb290Ijp0cnVlfQ.dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk";
    var r := Jwt.Check(token, 1300819380_000, Jwt.Rules([Jwt.Known(Jwt.Shared(secret))]));
    expect r == Success(Jwt.Claims(issuer := Some("joe"), expires := Some(1300819380_000), others := [("http://example.com/is_root", Json.Bool(true))]));

    var keys :- expect Jwt.KeysOf("{\"keys\":[{\"kty\":\"RSA\",\"kid\":\"r\",\"n\":\"ofgWCuLjybRlzo0tZWJjNiuSfb4p4fAkd_wWJcyQoTbji9k0l8W26mPddxHmfHQp-Vaw-4qPCJrcS2mJPMEzP1Pt0Bm4d4QlL-yRT-SFd2lZS-pCgNMsD1W_YpRPEwOWvG6b32690r2jZ47soMZo9wGzjb_7OMg0LOL-bSf63kpaSHSXndS5z5rexMdbBYUsLA9e-KXBdQOS-UTo7WTBEMa2R2CapHg665xsmtdVMTBQY4uDZlxvb3qCo5ZwKh9kG4LT6_I5IhlJH7aGhyxXFvUK-DWNmoudF8NAco9_h9iaGNj8q2ethFkMLs91kzk2PAcDTW9gb54h4FRWyuXpoQ\",\"e\":\"AQAB\"},{\"kty\":\"EC\",\"kid\":\"e\",\"use\":\"sig\",\"crv\":\"P-256\",\"x\":\"f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU\",\"y\":\"x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0\"},{\"kty\":\"oct\",\"k\":\"AAAA\"},{\"kty\":\"EC\",\"crv\":\"P-256\",\"x\":\"AAAA\",\"y\":\"AAAA\"},5]}");
    expect |keys| == 2 && keys[0].id == "r" && keys[1].id == "e";
    var rs := "eyJhbGciOiJSUzI1NiJ9.eyJpc3MiOiJqb2UiLA0KICJleHAiOjEzMDA4MTkzODAsDQogImh0dHA6Ly9leGFtcGxlLmNvbS9pc19yb290Ijp0cnVlfQ.cC4hiUPoj9Eetdgtv3hF80EGrhuB__dzERat0XF9g2VtQgr9PJbu3XOiZj5RZmh7AAuHIm4Bh-0Qc_lF5YKt_O8W2Fp5jujGbds9uJdbF9CUAr7t1dnZcAcQjbKBYNX4BAynRFdiuB--f_nZLgrnbyTyWzO75vRK5h6xBArLIARNPvkSjtQBMHlb1L07Qe7K0GarZRmB_eSN9383LcOLn6_dO--xi12jzDwusC-eOkHWEsqtFZESc6BfI7noOPqvhJ1phCnvWh6IeYI2w9QOYEUipUTI8np6LbgGY9Fs98rqVt5AXLIhWkWywlVmtVrBp0igcN_IoypGlUPQGe77Rw";
    var es := "eyJhbGciOiJFUzI1NiJ9.eyJpc3MiOiJqb2UiLA0KICJleHAiOjEzMDA4MTkzODAsDQogImh0dHA6Ly9leGFtcGxlLmNvbS9pc19yb290Ijp0cnVlfQ.DtEhU3ljbEg8L38VWAfUAqOyKAM6-Xx-F4GawxaepmXFCgfTjDxw5djxLa8ISlSApmWQxfKTUJqPP3-Kg6NU1Q";
    var theirs := Jwt.Rules(keys);
    expect Jwt.Check(rs, 1300819380_000, theirs).Success? && Jwt.Check(es, 1300819380_000, theirs).Success?;
    // Those that are no keys are left out.
    var broken := ["\"n\":\"\",\"e\":\"AQAB\"", "\"n\":\"ofgWCuLjybRlzo0tZWJjNiuSfb4p4fAk\",\"e\":\"\"", "\"n\":\"ofgWCuLjybRlzo0tZWJjNiuSfb4p4fAk\",\"e\":\"AAAA\"", "\"n\":\"AAAA\",\"e\":\"AQAB\""];
    for i := 0 to |broken| { expect Jwt.KeysOf("{\"keys\":[{\"kty\":\"RSA\"," + broken[i] + "}]}") == Success([]), broken[i]; }
    expect Jwt.KeysOf("{}").Failure? && Jwt.KeysOf("x").Failure? && Jwt.KeysOf("{\"keys\":[]}") == Success([]);
  }

  // ---------------------------------------------------------------- codes

  // RFC 6238, appendix B, cut to six digits.
  method {:test} MakesCodes() {
    var secret := Utf8.Encode("12345678901234567890");
    var cases := [(59, "287082"), (1111111109, "081804"), (1111111111, "050471"), (1234567890, "005924"), (2000000000, "279037"), (20000000000, "353130")];
    for i := 0 to |cases| {
      expect cases[i].0 >= 0;
      expect Codes.CodeAt(secret, cases[i].0 / 30) == cases[i].1, cases[i].1;
      expect Codes.StepOf(cases[i].1, secret, cases[i].0 * 1000, 0) == Some(cases[i].0 / 30);
      expect Codes.StepOf(cases[i].1, secret, cases[i].0 * 1000 + 30_000, 0) == Some(cases[i].0 / 30) && Codes.StepOf(cases[i].1, secret, cases[i].0 * 1000 + 60_000, 0) == None;
      expect Codes.StepOf(cases[i].1, secret, cases[i].0 * 1000, cases[i].0 / 30) == None;
    }
    expect Codes.Address(secret, "My shop", "ana@example.com") == "otpauth://totp/My%20shop:ana%40example.com?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=My%20shop";
    expect Codes.Base32([255]) == "74" && Codes.Base32([]) == "";
  }
}
