// Plus.Http.Origins: which site a request comes from. Pure.
//
// A browser sends a request that a page of any site asks for, with the cookies that belong to this server. So a server
// that knows its users by a cookie has to look where the request comes from; browsers say it in headers that a page
// cannot change.
module Plus.Http.Origins {
  import opened Std.Wrappers
  import opened Message

  // "https://example.com:8443" has the host "example.com:8443".
  function HostOf(origin: string): string {
    if "http://" <= origin then origin[7..] else if "https://" <= origin then origin[8..] else origin
  }

  // A page of this server is welcome, one of `origins` too ("https://app.example.com"), and with "*" everybody. Programs
  // that are no browsers send no Origin.
  predicate IsWelcome(request: Request, origins: seq<string>) {
    match request.Header("Origin")
    case None => true
    case Some(origin) =>
      "*" in origins || origin in origins
      || (request.Header("Host").Some? && HostOf(origin) == request.Header("Host").value)
  }

  // Reading changes nothing, so it does no harm when another site causes it.
  predicate IsReading(verb: Method) { verb in [GET, HEAD, OPTIONS] }

  // Whether a page of a site that is not welcome made the browser send this. Browsers say so in Sec-Fetch-Site; older
  // ones only say in Origin which site it was.
  predicate IsFromElsewhere(request: Request, origins: seq<string>) {
    var origin := request.Header("Origin").GetOr("");
    match request.Header("Sec-Fetch-Site")
    case Some(site) => site !in ["same-origin", "none"] && origin !in origins && "*" !in origins
    case None => !IsWelcome(request, origins)
  }

  lemma StrangersAreNotWelcome(request: Request, origins: seq<string>, origin: string)
    requires request.Header("Origin") == Some(origin) && origin !in origins && "*" !in origins
    requires request.Header("Host") != Some(HostOf(origin))
    ensures !IsWelcome(request, origins)
    ensures request.Header("Sec-Fetch-Site") !in [Some("same-origin"), Some("none")] ==> IsFromElsewhere(request, origins)
  {}
}
