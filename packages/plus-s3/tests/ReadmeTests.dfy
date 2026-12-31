// What README.md shows.
module PlusS3Readme {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Aws
  import Plus.Env
  import Plus.Files
  import Plus.S3
  import Plus.Text

  method Photos(photos: S3.Bucket, path: string, now: int) returns (r: Result<string, S3.Error>)
    decreases *
  {
    var _ :- photos.Upload("ana/1.png", path, "image/png");
    var bytes :- photos.Get("ana/1.png");                          // None when it is not there
    var link :- photos.Link("ana/1.png", now, seconds := 600);     // for a browser, without the keys
    return Success(if bytes.Some? then link else "");
  }

  method {:test} IsAsShown()
    decreases *
  {
    var server := Env.Get("PLUS_TEST_S3");
    if server.None? { print "SKIPPED: PLUS_TEST_S3 is not set\n"; return; }
    var parts := Text.Split(server.value, ' ');
    expect |parts| == 3;
    var photos := S3.Bucket("plus-readme", Aws.Keys(parts[1], parts[2]), endpoint := Some(parts[0]));
    var made := photos.Create();
    expect made.Success?, made;
    var folder :- expect Files.MakeTemporary();
    var written := Files.WriteText(folder + "/1.png", "no picture");
    expect written.Success?;
    var r := Photos(photos, folder + "/1.png", 1_767_225_600_000);
    expect r.Success? && Text.StartsWith(r.value, parts[0] + "/plus-readme/ana/1.png?X-Amz-") && !Text.Contains(r.value, parts[2]), r;
    var _ := photos.Delete("ana/1.png");
    var _ := Files.Delete(folder + "/1.png");
    var _ := Files.Delete(folder);
  }
}
