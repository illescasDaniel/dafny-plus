# Plus.Aws

Signs requests as Amazon wants them ("Signature Version 4"). For [S3](S3.md), and for whoever calls another service of Amazon with the [HTTP client](../../plus-http/src/Client.md):
those want the path encoded once more, which this does for every service that is not `"s3"`.

```dafny
var request := Aws.Request("GET", ["photos", "1.png"], [], [("host", "s3.eu-west-1.amazonaws.com")], bodyHash);
var headers := Aws.Headers(request, Aws.Scope("eu-west-1", "s3"), Aws.Keys(id, secret), now);
var query := Aws.Query(request, Aws.Scope("eu-west-1", "s3"), Aws.Keys(id, secret), now, seconds := 600);    // for a link
```

`Keys` has a third field, `session`, for keys that end after a while, as programs that run at Amazon get them.

## Proved

`SignsOneRequest`: two requests with the same text to sign are the same request, but for the order of the headers and of the query. So nobody can take a signature of one request and send another
one with it. Taken for granted, as everywhere: that nobody finds two texts with the same SHA-256.

Tested with the examples of Amazon's own documentation.
