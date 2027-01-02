// Run with `lem test`. SameText of Plus.Hash.
module SecretTests {
  import Plus.Hash

  method {:test} SameTexts() {
    var same := ["", "a", "hunter2", "é 🎉", "ab\0c"];
    for i := 0 to |same| {
      for j := 0 to |same| {
        var equal := Hash.SameText(same[i], same[j]);
        expect equal == (i == j), same[i];
      }
    }
    var shorter := Hash.SameText("secret", "secre");
    var longer := Hash.SameText("secret", "secrets");
    var padded := Hash.SameText("a", "a ");   // what is compared behind the end of the secret is a space
    var last := Hash.SameText("🎉x", "🎉y");
    var high := Hash.SameText("\U{10000}", "\0");   // the same in the lower 16 bits
    expect !shorter && !longer && !padded && !last && !high;
  }
}
