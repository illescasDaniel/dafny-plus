module PlusRangesTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Http.Ranges

  function Get(headers: Headers, verb: Method := GET): Request {
    Request(verb, "/", "", headers, [])
  }

  method {:test} WhatIsAsked() {
    var cases: seq<(string, nat, Selection)> := [
      ("bytes=0-0", 10, Part(0, 0)), ("bytes=2-5", 10, Part(2, 5)), ("Bytes=2-5", 10, Part(2, 5)), ("bytes= 2 - 5 ", 10, Part(2, 5)),
      ("bytes=2-", 10, Part(2, 9)), ("bytes=2-100", 10, Part(2, 9)), ("bytes=-3", 10, Part(7, 9)), ("bytes=-100", 10, Part(0, 9)),
      ("bytes=10-", 10, Beyond), ("bytes=10-11", 10, Beyond), ("bytes=-0", 10, Beyond), ("bytes=0-", 0, Beyond), ("bytes=-5", 0, Whole),
      ("bytes=99999999999999999999999999-", 10, Beyond),
      // Not understood, or several parts.
      ("bytes=5-2", 10, Whole), ("bytes=0-1,4-5", 10, Whole), ("bytes=", 10, Whole), ("bytes=-", 10, Whole), ("bytes=a-b", 10, Whole),
      ("bytes=1-2-3", 10, Whole), ("bytes=+1-2", 10, Whole), ("items=1-2", 10, Whole), ("byte", 10, Whole), ("", 10, Whole)];
    for i := 0 to |cases| {
      expect Wanted(cases[i].0, cases[i].1) == cases[i].2, cases[i].0;
    }
  }

  method {:test} Conditions() {
    var tag, date := "\"7-10\"", "Thu, 01 Jan 1970 00:00:00 GMT";
    var range := ("Range", "bytes=1-2");
    expect Choose(Get([range]), tag, date, 10) == Part(1, 2);
    expect Choose(Get([range], HEAD), tag, date, 10) == Whole;
    expect Choose(Get([range], POST), tag, date, 10) == Whole;
    expect Choose(Get([range, ("If-Range", tag)]), tag, date, 10) == Part(1, 2);
    expect Choose(Get([range, ("If-Range", date)]), tag, date, 10) == Part(1, 2);
    expect Choose(Get([range, ("If-Range", "\"other\"")]), tag, date, 10) == Whole;
    expect Choose(Get([range, ("If-Range", "W/" + tag)]), tag, date, 10) == Whole;
    expect Choose(Get([range, ("If-Range", "W/" + tag)]), "W/" + tag, "", 10) == Whole;
    expect Choose(Get([range, ("If-Range", "")]), tag, "", 10) == Whole;
    var named := [tag, "W/" + tag, "\"a\", " + tag, "*", "  *  "];
    for i := 0 to |named| {
      expect Choose(Get([("If-None-Match", named[i]), range]), tag, date, 10) == Unchanged, named[i];
      expect Choose(Get([("If-None-Match", named[i])], HEAD), tag, date, 10) == Unchanged, named[i];
      expect Choose(Get([("If-None-Match", named[i])], PUT), tag, date, 10) == Whole, named[i];
    }
    expect Choose(Get([("If-None-Match", "\"7\", \"10\""), range]), tag, date, 10) == Part(1, 2);
    // Without a tag, no text names the version.
    expect Choose(Get([("If-None-Match", "")]), "", "", 10) == Whole;
  }

  method {:test} Dates() {
    var cases: seq<(int, string)> := [
      (0, "Thu, 01 Jan 1970 00:00:00 GMT"), (784111777_999, "Sun, 06 Nov 1994 08:49:37 GMT"),
      (1_798_907_105_774, "Sat, 02 Jan 2027 16:25:05 GMT"), (-1_000, "Wed, 31 Dec 1969 23:59:59 GMT")];
    for i := 0 to |cases| {
      expect HttpDate(cases[i].0) == cases[i].1, HttpDate(cases[i].0);
    }
  }

  method {:test} TheAnswer() {
    var head := EmptyResponse(200).WithHeader("Content-Type", "video/mp4");
    var tag := "\"0-10\"";
    var all := Prepare(Get([]), head, 10, Some(0));
    expect all.from == 0 && all.length == 10 && all.head.status == 200;
    expect all.head.Header("Content-Length") == Some("10") && all.head.Header("Accept-Ranges") == Some("bytes");
    expect all.head.Header("ETag") == Some(tag) && all.head.Header("Last-Modified") == Some("Thu, 01 Jan 1970 00:00:00 GMT");
    var part := Prepare(Get([("Range", "bytes=-4")]), head, 10, Some(0));
    expect part.from == 6 && part.length == 4 && part.head.status == 206;
    expect part.head.Header("Content-Range") == Some("bytes 6-9/10") && part.head.Header("Content-Length") == Some("4");
    var beyond := Prepare(Get([("Range", "bytes=10-")]), head, 10, Some(0));
    expect beyond.length == 0 && beyond.head.status == 416 && beyond.head.Header("Content-Range") == Some("bytes */10");
    expect beyond.head.Header("Content-Type") == None && beyond.head.Header("Content-Length") == Some("0");
    var known := Prepare(Get([("If-None-Match", tag)]), head, 10, Some(0));
    expect known.length == 0 && known.head.status == 304 && known.head.Header("ETag") == Some(tag);
    expect known.head.Header("Content-Type") == None && known.head.Header("Content-Length") == None;
    // A tag of the program's own counts.
    var own := Prepare(Get([("If-None-Match", "\"v2\"")]), head.WithHeader("ETag", "\"v2\""), 10, Some(0));
    expect own.head.status == 304;
    // Nothing is known of the time: no tag, and no part of a version that has none.
    var unknown := Prepare(Get([("Range", "bytes=0-1"), ("If-Range", "")]), head, 10, None);
    expect unknown.head.status == 200 && unknown.head.Header("ETag") == None && unknown.head.Header("Last-Modified") == None;
    // Only a 200 is answered in parts.
    var page := Prepare(Get([("Range", "bytes=0-1")]), head.(status := 404), 10, Some(0));
    expect page.head.status == 404 && page.length == 10 && page.head.Header("Accept-Ranges") == None;
  }
}
