// The vectors of RFC 7914 (without the one that needs 1 GiB) and some that Python's hashlib.scrypt made.
module PlusScryptTests {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Scrypt
  import Plus.Utf8
  import Plus.Hex

  datatype Vector = Vector(password: string, salt: string, n: nat, r: nat, p: nat, length: nat, key: string)

  method {:test} TheVectors() {
    var vectors := [
      Vector("", "", 16, 1, 1, 64,
        "77d6576238657b203b19ca42c18a0497f16b4844e3074ae8dfdffa3fede21442fcd0069ded0948f8326a753a0fc81f17e8d3e0fb2e0d3628cf35e20c38d18906"),
      Vector("password", "NaCl", 1024, 8, 16, 64,
        "fdbabe1c9d3472007856e7190d01e9fe7c6ad7cbc8237830e77376634b3731622eaf30d92e22a3886ff109279d9830dac727afb94a83ee6d8360cbdfa2cc0640"),
      Vector("pleaseletmein", "SodiumChloride", 16384, 8, 1, 64,
        "7023bdcb3afd7348461c06cd81fd38ebfda8fbba904f8e3ea9b543f6545da1f2d5432955613f0fcf62d49705242a9af9e61e85dc0d651e40dfcf017b45575887"),
      Vector("contraseña 🔑 ñ", "0123456789abcdef", 16384, 8, 1, 32,
        "885b57c850df004cb5370099de13cd88991c478a3d5b9ce1fb257623026d404c"),
      Vector("abc", "s", 16, 2, 3, 20, "62daee3bc38d1fa31e734b67e23e654f825936f8")
    ];
    for i := 0 to |vectors| {
      var v := vectors[i];
      expect Scrypt.IsPossible(v.n, v.r, v.p, v.length);
      var key := Scrypt.Derive(Utf8.Encode(v.password), Utf8.Encode(v.salt), v.n, v.r, v.p, v.length);
      expect key.Success?, v.password;
      expect Hex.OfBytes(key.value) == v.key, v.password;
    }
  }

  method {:test} WhatIsRefused() {
    // n, r, p, length
    var refused: seq<(nat, nat, nat, nat)> := [
      (0, 8, 1, 32), (1, 8, 1, 32), (1000, 8, 1, 32), (16, 0, 1, 32), (16, 8, 0, 32), (16, 8, 1, 0), (16, 8, 1, 0x10_0001),
      (0x1_0000, 1, 1, 32), (0x4000_0000, 8, 1, 32), (2, 8, 0x100_0000, 32), (0x10_0000, 8, 8, 32)];
    for i := 0 to |refused| {
      var (n, r, p, length) := refused[i];
      expect !Scrypt.IsPossible(n, r, p, length);
    }
    expect Scrypt.IsPossible(0x8000, 1, 1, 1) && Scrypt.IsPossible(0x2_0000, 8, 1, 32) && Scrypt.IsPossible(0x10_0000, 8, 1, 64);
  }
}
