// Plus.Http.RateLimit: so many requests in so much time for every client, and no more.
//
//   var limited := new RateLimit.Limited(RateLimit.PerMinute(100), app);
//
// Between two requests, a client gets back a little of what it may do: with PerMinute(100), one request every 0.6 s,
// up to 100 at once after a minute of rest. The rule (Take) is pure; lemma NotTooMany is what it promises.
module Plus.Http.RateLimit {
  import opened Std.Wrappers
  import opened Message
  import Server
  import Handling
  import Clock
  import Format
  import Shared
  import Text

  type positive = n: nat | n > 0 witness 1

  // `count` requests at once, and as many again in every `milliseconds`.
  datatype Limit = Limit(count: positive, milliseconds: positive)
  {
    // The time that one request costs, in nanoseconds.
    function Cost(): positive { if milliseconds * 1_000_000 < count then 1 else milliseconds * 1_000_000 / count }

    // How far ahead of the clock a client can be.
    function Most(): nat { Cost() * count }
  }

  function PerSecond(count: positive): Limit { Limit(count, 1000) }
  function PerMinute(count: positive): Limit { Limit(count, 60_000) }
  function PerHour(count: positive): Limit { Limit(count, 3_600_000) }

  datatype Decision =
    | Allowed
    | Refused(nanoseconds: nat)   // until a request would be allowed

  // ---------------------------------------------------------------- the rule

  // Every request moves the `paid` time of a client by its cost: from now, or from where it was. When that would be
  // more than Most ahead of the clock, the request is refused and costs nothing.
  function Take(limit: Limit, paid: nat, now: nat): (nat, Decision) {
    var next := (if paid < now then now else paid) + limit.Cost();
    if next <= now + limit.Most() then (next, Allowed) else (paid, Refused(next - now - limit.Most()))
  }

  // The number of requests allowed out of those at the given times.
  function CountAllowed(limit: Limit, paid: nat, times: seq<nat>): nat
    decreases |times|
  {
    if |times| == 0 then 0
    else
      var (next, decision) := Take(limit, paid, times[0]);
      (if decision.Allowed? then 1 else 0) + CountAllowed(limit, next, times[1..])
  }

  ghost predicate InOrder(times: seq<nat>) { forall i, j | 0 <= i < j < |times| :: times[i] <= times[j] }

  // In any stretch of time, from times[0] to the last one, a client gets at most `count` requests and one more for
  // every Cost() that passes, whatever it did before.
  lemma NotTooMany(limit: Limit, paid: nat, times: seq<nat>)
    requires |times| > 0 && InOrder(times)
    ensures CountAllowed(limit, paid, times) * limit.Cost() <= times[|times| - 1] - times[0] + limit.Most()
  {
    assert forall t <- times :: times[0] <= t <= times[|times| - 1];
    Spent(limit, paid, times, times[0], times[|times| - 1]);
  }

  // All that was paid is between the first moment and the most that is possible at the last one.
  lemma Spent(limit: Limit, paid: nat, times: seq<nat>, first: nat, last: nat)
    requires InOrder(times) && first <= last && forall t <- times :: first <= t <= last
    ensures CountAllowed(limit, paid, times) * limit.Cost()
            <= (if paid > last + limit.Most() then 0
                else last + limit.Most() - (if paid < first then first else paid))
    decreases |times|
  {
    if |times| > 0 {
      var now, rest := times[0], times[1..];
      assert now in times && forall t <- rest :: t in times;
      var (next, decision) := Take(limit, paid, now);
      Spent(limit, next, rest, first, last);
      assert CountAllowed(limit, paid, times) * limit.Cost()
          == (if decision.Allowed? then limit.Cost() else 0) + CountAllowed(limit, next, rest) * limit.Cost();
    }
  }

  // The same moment costs one client nothing of what another one has: a client that comes for the first time is allowed.
  lemma FirstIsAllowed(limit: Limit, now: nat)
    ensures Take(limit, 0, now).1 == Allowed
  {
    var cost: nat, count: nat := limit.Cost(), limit.count;
    assert cost * count == cost * (count - 1) + cost;
    assert cost * (count - 1) >= 0;
  }

  // ---------------------------------------------------------------- many clients

  // What is known of the clients. Those who have been quiet are forgotten now and then, which changes nothing for
  // them; when there are more than `most` all the same, the new ones share one place, so memory has a limit.
  datatype Clients = Clients(paid: map<string, nat>, cleanedAt: nat)
  {
    function Cleaned(now: nat): Clients {
      Clients(map key <- paid | paid[key] > now :: paid[key], now)
    }

    function Ask(limit: Limit, most: nat, key: string, now: nat): (Clients, Decision) {
      var here := if |paid| >= most && key !in paid && now > cleanedAt + limit.Most() then Cleaned(now) else this;
      var place := if key in here.paid || |here.paid| < most then key else "";
      var (next, decision) := Take(limit, if place in here.paid then here.paid[place] else 0, now);
      (here.(paid := here.paid[place := next]), decision)
    }
  }

  // There are never more places than that, and the shared one.
  lemma MemoryHasALimit(clients: Clients, limit: Limit, most: nat, key: string, now: nat)
    requires |clients.paid.Keys - {""}| <= most
    ensures |clients.Ask(limit, most, key, now).0.paid.Keys - {""}| <= most
  {
    var here := if |clients.paid| >= most && key !in clients.paid && now > clients.cleanedAt + limit.Most()
      then clients.Cleaned(now) else clients;
    Fewer(here.paid.Keys - {""}, clients.paid.Keys - {""});
    var after := clients.Ask(limit, most, key, now).0.paid.Keys - {""};
    if key in here.paid || |here.paid| >= most || key == "" {
      assert after == here.paid.Keys - {""};
    } else {
      assert after == here.paid.Keys - {""} + {key};
      Fewer(here.paid.Keys - {""}, here.paid.Keys);
      assert |here.paid.Keys| == |here.paid|;
    }
  }

  lemma Fewer<T>(a: set<T>, b: set<T>)
    requires a <= b
    ensures |a| <= |b|
  {
    if a != {} {
      var x :| x in a;
      Fewer(a - {x}, b - {x});
    }
  }

  // For any thread: one Limiter for all requests.
  class Limiter {
    const limit: Limit
    const most: nat
    const clients: Shared.Variable<Clients>

    constructor (limit: Limit, most: nat := 100_000)
      ensures fresh(this)
    {
      var clients := Shared.NewVariable(Clients(map[], 0));
      this.limit, this.most, this.clients := limit, most, clients;
    }

    method Ask(key: string) returns (decision: Decision) {
      var now := Clock.Monotonic();
      var limit, most := limit, most;
      decision := clients.Update((all: Clients) => all.Ask(limit, most, key, now.nanoseconds));
    }
  }

  // ---------------------------------------------------------------- who it is

  // A home or a server has many IPv6 addresses, usually all those with the same first 64 bits: they count as one.
  // Other addresses are what they are. "2001:db8::1" is "2001:db8:0:0". Some proxies add a port, which is another one for
  // each connection: it does not count.
  function Network(address: string): string { NetworkOf(WithoutPort(WithoutBrackets(address))) }

  // "[2001:db8::1]:443" is "2001:db8::1".
  function WithoutBrackets(address: string): string {
    if |address| == 0 || address[0] != '[' then address
    else
      match Text.IndexOf(address, ']')
      case Some(i) => address[1..i]
      case None => address
  }

  // "1.2.3.4:5678" is "1.2.3.4", and so is "::ffff:1.2.3.4".
  function WithoutPort(address: string): string {
    if '.' !in address then address
    else
      var parts := Text.Split(address, ':');
      if |parts| == 2 then parts[0] else parts[|parts| - 1]
  }

  function NetworkOf(address: string): string {
    if ':' !in address then address
    else
      var (left, right) := match Text.Find(address, "::")
        case Some(i) => (Groups(address[..i]), Groups(address[i + 2..]))
        case None => (Groups(address), []);
      var missing := if |left| + |right| < 8 then 8 - |left| - |right| else 0;
      var all := left + seq(missing, _ => "0") + right;
      Text.Join(if |all| > 4 then all[..4] else all, ":")
  }

  // "0DB8" is "db8".
  function Groups(text: string): seq<string> {
    var groups := Text.NonEmpty(Text.Split(Text.ToLowerAscii(text), ':'));
    seq(|groups|, i requires 0 <= i < |groups| => WithoutZeros(groups[i]))
  }

  function WithoutZeros(group: string): string { if |group| > 1 && group[0] == '0' then WithoutZeros(group[1..]) else group }

  function ClientOf(request: Request): string { Network(request.client) }

  // Behind `proxies` servers of your own, each of which adds the address it sees to X-Forwarded-For, the client is the
  // one that the first of them saw. What stands before that in the header, the client may have written itself.
  function ClientBehind(proxies: nat, request: Request): string {
    var seen := Addresses(HeaderValues(request.headers, "X-Forwarded-For"));
    if proxies == 0 || proxies > |seen| then ClientOf(request) else Network(seen[|seen| - proxies])
  }

  function Addresses(values: seq<string>): seq<string> {
    if |values| == 0 then [] else Trimmed(Text.Split(values[0], ',')) + Addresses(values[1..])
  }

  function Trimmed(parts: seq<string>): seq<string> {
    seq(|parts|, i requires 0 <= i < |parts| => Text.Trim(parts[i]))
  }

  // ---------------------------------------------------------------- the handler

  function TooMany(nanoseconds: nat): Response {
    TextResponse(429, "Too many requests\n").WithHeader("Retry-After", Format.Nat((nanoseconds + 999_999_999) / 1_000_000_000))
  }

  // Answers 429 to clients that ask too often. `key` says who a client is, or what counts together: ClientOf, or
  // request => ClientBehind(1, request), or something of the request such as its path.
  class Limited extends Server.Handler {
    const limiter: Limiter
    const key: Request -> string
    const next: Handling.Handler

    constructor (limit: Limit, next: Handling.Handler, key: Request -> string := ClientOf) {
      var limiter := new Limiter(limit);
      this.limiter, this.key, this.next := limiter, key, next;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var decision := limiter.Ask(key(request));
      match decision
      case Refused(nanoseconds) => response := TooMany(nanoseconds);
      case Allowed => response := next.Handle(request);
    }
  }
}
