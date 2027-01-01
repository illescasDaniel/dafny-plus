module S3Tests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Aws = Plus.Aws
  import Date = Plus.Date
  import Env = Plus.Env
  import Client = Plus.Http.Client
  import Compress = Plus.Compress
  import Files = Plus.Files
  import Random = Plus.Random
  import S3 = Plus.S3
  import Text = Plus.Text
  import Clock = Plus.Clock
  import Url = Plus.Url
  import Utf8 = Plus.Utf8

  // The examples in Amazon's documentation.
  const Keys := Aws.Keys("AKIAIOSFODNN7EXAMPLE", "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY")
  const Friday := 1_369_353_600_000
  const Host := ("host", "examplebucket.s3.amazonaws.com")
  const Empty := "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

  method SignedAs(request: Aws.Request, expected: string)
  {
    var headers := Aws.Headers(request, Aws.Scope("us-east-1", "s3"), Keys, Friday);
    expect |headers| > 0 && headers[|headers| - 1].0 == "authorization";
    expect Text.EndsWith(headers[|headers| - 1].1, ",Signature=" + expected), headers;
  }

  // Not in the documentation; this is what botocore signs.
  method {:test} AnotherService() {
    var request := Aws.Request("GET", ["2015-03-31", "functions", "arn:aws:lambda:eu-west-1:1:function:f"], [], [("host", "lambda.us-east-1.amazonaws.com")], Empty);
    var headers := Aws.Headers(request, Aws.Scope("us-east-1", "lambda"), Keys, Friday);
    expect Text.EndsWith(headers[|headers| - 1].1, ",Signature=12bced77f8633b85d50052f1468359d2de599ca8ee2e607487bc86c8733d0101"), headers;
  }

  method {:test} AsAmazonSays() {
    expect Aws.Time(Friday) == "20130524T000000Z";
    SignedAs(Aws.Request("GET", ["test.txt"], [], [Host, ("range", "bytes=0-9")], Empty), "f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41");
    SignedAs(Aws.Request("PUT", ["test$file.text"], [], [("date", "Fri, 24 May 2013 00:00:00 GMT"), Host, ("x-amz-storage-class", "REDUCED_REDUNDANCY")],
      "44ce7dd67c959e0d3524ffac1771dfbba87d2b6b4b4e99e42034a8b803f8b072"), "98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd");
    SignedAs(Aws.Request("GET", [""], [("lifecycle", "")], [Host], Empty), "fea454ca298b7da1c68078a5d1bdbfbbe0d65c699e0f91ac7a200a0136783543");
    SignedAs(Aws.Request("GET", [""], [("prefix", "J"), ("max-keys", "2")], [Host], Empty), "34b48302e7b5fa45bde8084f4b7868a86f0a534bc59db6670ed5711ef69dc6f7");
    var query := Aws.Query(Aws.Request("GET", ["test.txt"], [], [Host], Aws.Unsigned), Aws.Scope("us-east-1", "s3"), Keys, Friday, 86400);
    expect query[|query| - 1] == ("X-Amz-Signature", "aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"), query;
  }

  method {:test} NamesAndPlaces() {
    var bucket := S3.Bucket("photos", Keys, "eu-west-1");
    expect bucket.Place() == Success(S3.Place("https://photos.s3.eu-west-1.amazonaws.com", "photos.s3.eu-west-1.amazonaws.com", []));
    expect bucket.(name := "my.photos").Place() == Success(S3.Place("https://s3.eu-west-1.amazonaws.com", "s3.eu-west-1.amazonaws.com", ["my.photos"]));
    expect bucket.(endpoint := Some("http://localhost:9000/")).Place() == Success(S3.Place("http://localhost:9000", "localhost:9000", ["photos"]));
    expect bucket.(endpoint := Some("https://x.example:443")).Place() == Success(S3.Place("https://x.example", "x.example", ["photos"]));
    expect bucket.(region := "x.example/").Place().Failure?;
    var others := ["ftp://x.example", "https://me:secret@x.example", "https://x.example/a", "https://x.example?a", "x.example", "https://x.example#a"];
    for i := 0 to |others| { expect bucket.(endpoint := Some(others[i])).Place() == Failure(S3.BadBucket(others[i])), others[i]; }
    expect S3.IsKey("a//b.png") && S3.IsKey("/a") && S3.IsKey("...") && S3.IsKey("a b+c%2F\U{20}");
    expect !S3.IsKey("") && !S3.IsKey("../a") && !S3.IsKey("a/./b") && !S3.IsKey(seq(1025, _ => 'a'));
    expect !S3.IsBucketName("a/b") && !S3.IsBucketName("Photos") && !S3.IsBucketName("a..b") && !S3.IsBucketName("ab") && S3.IsBucketName("a.b-1");
    expect S3.OfHttpDate("Wed, 21 Oct 2015 07:28:00 GMT") == Some(1_445_412_480_000);
    expect S3.OfHttpDate("Wed, 21 Okt 2015 07:28:00 GMT").None? && S3.OfHttpDate("").None?;
    // Headers that would change the request, or that the service would see otherwise.
    var bad := [("Host", "x"), ("a b", "x"), ("a", "x\r\nb: c"), ("a", " x"), ("a", "x  y"), ("x-amz-content-sha256", "x"), ("", "x"), ("a", "\U{e9}")];
    for i := 0 to |bad| { expect bucket.Signed("GET", "a", [], [bad[i]], Empty, Friday) == Failure(S3.BadHeader(bad[i].0)), bad[i]; }
    expect bucket.Signed("PUT", "a", [], [("content-type", "a/b"), ("x-a", "1"), ("Content-Type", "a/c")], Empty, Friday) == Failure(S3.BadHeader("Content-Type"));
  }

  method {:test} Pages() {
    var text := "<?xml version=\"1.0\" encoding=\"UTF-8\"?><ListBucketResult xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Name>b</Name><IsTruncated>true</IsTruncated>"
      + "<Contents><Key>a+b%2Fc%26</Key><LastModified>2009-10-12T17:50:30.000Z</LastModified><ETag>&quot;fba9dede5f27731c9771645a39863328&quot;</ETag><Size>434234</Size></Contents>"
      + "<CommonPrefixes><Prefix>x%2F</Prefix></CommonPrefixes><NextContinuationToken>1ueGcxLPRx1Tr/XYExHnhbYLgveDs2J/wm36Hy4vbOwM=</NextContinuationToken></ListBucketResult>";
    expect S3.PageOf(text) == Some(S3.Page([S3.Object("a b/c&", 434234, 1_255_369_830_000, "fba9dede5f27731c9771645a39863328")], ["x/"], Some("1ueGcxLPRx1Tr/XYExHnhbYLgveDs2J/wm36Hy4vbOwM="))), S3.PageOf(text);
    expect S3.PageOf("<Error/>").None? && S3.PageOf("").None? && S3.PageOf("<ListBucketResult><Contents/></ListBucketResult>").None?;
  }

  // PLUS_TEST_S3 says where a service is: "http://127.0.0.1:9000 USER PASSWORD". The bucket "plus-test" is made there, and what the tests put into it is taken out again.
  method {:test} {:isolate_assertions} WithAService()
    decreases *
  {
    var place := Env.Get("PLUS_TEST_S3");
    if place.None? { print "SKIPPED: PLUS_TEST_S3 is not set\n"; return; }
    var parts := Text.Split(place.value, ' ');
    expect |parts| == 3;
    var bucket := S3.Bucket("plus-test", Aws.Keys(parts[1], parts[2]), "us-east-1", Some(parts[0]));
    var made := bucket.Create();
    expect made.Success?, made;
    made := bucket.Create();
    expect made.Success?, made;
    var at := Random.Uuid();
    at := at + "/";
    Whole(bucket, at);
    Odd(bucket, at);
    Many(bucket, at);
    AsFiles(bucket, at);
    Linked(bucket, at);
    Refused(bucket, at);
  }

  method Whole(bucket: S3.Bucket, at: string)
  decreases *
  {
    var none := bucket.Get(at + "a");
    expect none == Success(None), none;
    var about := bucket.About(at + "a");
    expect about == Success(None), about;
    var gone := bucket.Delete(at + "a");
    expect gone.Success?, gone;
    var put := bucket.Put(at + "a", [1, 2, 3], "image/png", [("x-amz-meta-By", "Ana"), ("cache-control", "max-age=60")]);
    expect put.Success?, put;
    var got := bucket.Get(at + "a");
    expect got == Success(Some([1, 2, 3])), got;
    got := bucket.Get(at + "a", 2);
    expect got == Failure(S3.TooLarge(2)), got;
    about := bucket.About(at + "a");
    var now := Clock.UnixMilliseconds();
    expect about.Success? && about.value.Some? && about.value.value.size == 3 && now - 60_000 < about.value.value.modified < now + 60_000 && about.value.value.tag != "", about;
    var fresh_ := bucket.PutNew(at + "a", [9]);
    expect fresh_ == Success(false), fresh_;
    fresh_ := bucket.PutNew(at + "b", []);
    expect fresh_ == Success(true), fresh_;
    got := bucket.Get(at + "b");
    expect got == Success(Some([])), got;
    var copied := bucket.Copy(at + "a", at + "c d");
    expect copied == Success(true), copied;
    copied := bucket.Copy(at + "nothing", at + "e");
    expect copied == Success(false), copied;
    got := bucket.Get(at + "c d");
    expect got == Success(Some([1, 2, 3])), got;
    gone := bucket.Delete(at + "a");
    expect gone.Success?, gone;
    got := bucket.Get(at + "a");
    expect got == Success(None), got;
    // It says that it is compressed, and it is. What was put there is what comes back.
    var small := Compress.Compress([1, 2, 3], Compress.Gzip);
    put := bucket.Put(at + "z", small, "text/plain", [("content-encoding", "gzip")]);
    expect put.Success?, put;
    got := bucket.Get(at + "z");
    expect got == Success(Some(small)), got;
    gone := bucket.Delete(at + "z");
    expect gone.Success?, gone;
  }

  // Names with all that addresses find special.
  method Odd(bucket: S3.Bucket, at: string)
  decreases *
  {
    var names := ["a b", "a+b", "a%2Fb", "%", "a?b=c&d", "a#b", "\U{e9}\U{1F600}", "a..b", "...", "~a", "a'(b)*!", "a=b;c,d:e@f$g", "<&>\"", "a\\b"];
    for i := 0 to |names| {
      var put := bucket.Put(at + "odd/" + names[i], [i as uint8]);
      expect put.Success?, (names[i], put);
    }
    var seen: set<string> := {};
    var page := bucket.List(at + "odd/");
    expect page.Success? && |page.value.objects| == |names|, page;
    for i := 0 to |names| {
      expect at + "odd/" + names[i] in set o <- page.value.objects :: o.key, names[i];
      var got := bucket.Get(at + "odd/" + names[i]);
      expect got == Success(Some([i as uint8])), (names[i], got);
      var gone := bucket.Delete(at + "odd/" + names[i]);
      expect gone.Success?, gone;
    }
  }

  method Many(bucket: S3.Bucket, at: string)
  {
    var names := ["m/1", "m/2", "m/x/1", "m/x/2", "m/y/1"];
    for i := 0 to |names| {
      var put := bucket.Put(at + names[i], [0]);
      expect put.Success?, put;
    }
    var page := bucket.List(at + "m/", most := 2);
    expect page.Success? && page.value.next.Some?, page;
    expect OfPage(page.value) == [at + "m/1", at + "m/2"], page;
    var second := bucket.List(at + "m/", page.value.next, most := 2);
    expect second.Success? && OfPage(second.value) == [at + "m/x/1", at + "m/x/2"], second;
    page := bucket.List(at + "m/", inFolders := true);
    expect page.Success? && page.value.folders == [at + "m/x/", at + "m/y/"] && page.value.next.None?, page;
    expect OfPage(page.value) == [at + "m/1", at + "m/2"], page;
    page := bucket.List(at + "nothing");
    expect page == Success(S3.Page([], [], None)), page;
    for i := 0 to |names| { var _ := bucket.Delete(at + names[i]); }
  }

  function OfPage(page: S3.Page): seq<string> { seq(|page.objects|, i requires 0 <= i < |page.objects| => page.objects[i].key) }

  method AsFiles(bucket: S3.Bucket, at: string)
    decreases *
  {
    var folder := Files.MakeTemporary();
    expect folder.Success?;
    var one, two := folder.value + "/one", folder.value + "/two";
    var bytes := seq(3_000_000, i => (i * 7 / 5 % 251) as uint8);
    var written := Files.WriteBytes(one, bytes);
    expect written.Success?, written;
    var put := bucket.Upload(at + "file", one);
    expect put.Success?, put;
    var got := bucket.Download(at + "file", two);
    expect got == Success(true), got;
    var read := Files.ReadBytes(two);
    expect read == Success(bytes);
    got := bucket.Download(at + "file", folder.value + "/three", most := 2_999_999);
    expect got == Failure(S3.TooLarge(2_999_999)), got;
    got := bucket.Download(at + "nothing", folder.value + "/three");
    expect got == Success(false), got;
    var there := Files.Exists(folder.value + "/three");
    expect !there;
    put := bucket.Upload(at + "file", folder.value + "/three");
    expect put.Failure? && put.error.NoFile?, put;
    var _ := bucket.Delete(at + "file");
    var _ := Files.DeleteFolder(folder.value);
  }

  method Linked(bucket: S3.Bucket, at: string)
  {
    var now := Clock.UnixMilliseconds();
    var options := Client.Options(10_000, false);
    var put :- expect bucket.Link(at + "l \U{e9}", now, 60, Client.Message.PUT, [("Content-Type", "image/png")]);
    // Another kind of content is not what was allowed.
    var answer := Client.Send(Client.Message.PUT, put, [("Content-Type", "text/html")], [4, 5], options);
    expect answer.Success? && answer.value.status == 403, answer;
    answer := Client.Send(Client.Message.PUT, put, [("Content-Type", "image/png")], [4, 5], options);
    expect answer.Success? && answer.value.status == 200, answer;
    var link :- expect bucket.Link(at + "l \U{e9}", now, 60);
    answer := Client.Send(Client.Message.GET, link, [], [], options);
    expect answer.Success? && answer.value.status == 200 && answer.value.body == [4, 5], answer;
    // It is for reading, for this object, and for a minute.
    answer := Client.Send(Client.Message.PUT, link, [], [4, 5], options);
    expect answer.Success? && answer.value.status == 403, answer;
    var late :- expect bucket.Link(at + "l \U{e9}", now - 120_000, 60);
    answer := Client.Send(Client.Message.GET, late, [], [], options);
    expect answer.Success? && answer.value.status == 403, answer;
    var _ := bucket.Delete(at + "l \U{e9}");
  }

  method Refused(bucket: S3.Bucket, at: string)
    decreases *
  {
    var wrong := bucket.(keys := Aws.Keys(bucket.keys.id, "wrong"));
    var got := wrong.Get(at + "a");
    expect got.Failure? && got.error.Refused? && got.error.status == 403 && got.error.code == "SignatureDoesNotMatch", got;
    got := bucket.(name := "plus-test-that-is-not-there").Get(at + "a");
    expect got.Failure? && got.error.Refused? && got.error.code == "NoSuchBucket", got;
    // More than a connection takes at once: some services refuse it before it is sent, others in the middle.
    var _ :- expect Files.WriteBytes("s3-refused.tmp", seq(20_000_000, _ => 0));
    var none := wrong.Upload(at + "a", "s3-refused.tmp");
    expect none.Failure? && none.error.Refused? && none.error.code == "SignatureDoesNotMatch", none;
    none := bucket.(name := "plus-test-that-is-not-there").Upload(at + "a", "s3-refused.tmp");
    expect none.Failure? && none.error.Refused? && none.error.code == "NoSuchBucket", none;
    var _ := Files.Delete("s3-refused.tmp");
    var about := wrong.About(at + "a");
    expect about.Failure? && S3.Describe(about.error) == "the service says 403 and not why", about;
    var long := seq(250, _ => 'n');
    var _ :- expect bucket.Put(at + "long", [1, 2]);
    var there := bucket.Download(at + "long", long);
    expect there == Success(true), there;
    var _ := Files.Delete(long);
    var _ := bucket.Delete(at + "long");
    got := bucket.Get("../a");
    expect got == Failure(S3.BadKey("../a")), got;
    got := bucket.(endpoint := Some("http://127.0.0.1:1"), timeoutMilliseconds := 200).Get(at + "a");
    expect got.Failure? && got.error.NoConnection?, got;
  }
}
