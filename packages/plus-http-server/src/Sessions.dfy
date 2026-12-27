// Plus.Http.Sessions: remembers who a browser is, from one request to the next.
//
//   var sessions := new Sessions.Sessions(new Sessions.Memory());
//   ... response := sessions.Begin(request, response, "user 7");      // after a login
//   ... var session := sessions.Current(request);                     // Success(Some("user 7"))
//   ... response := sessions.End(request, response);                  // a logout
//
// The browser gets a cookie with 256 random bits, and nothing else. The store keeps only their SHA-256 digest, so
// somebody who reads the store cannot be anybody. Cookies go with requests that other sites cause too: put
// Middleware.OwnPagesOnly around handlers that change something for a session.
module Plus.Http.Sessions {
  import opened Std.Wrappers
  import opened Message
  import Clock
  import Cookies
  import Hash
  import Hex
  import Random
  import Shared
  import Utf8

  // What a store keeps for one session. Times are Clock.Instant.unixMilliseconds.
  datatype Stored = Stored(data: string, began: int, seen: int)

  // The store could not be used: for a log, not for the client.
  datatype Error = StoreFailed(message: string)

  // Where sessions are kept. Called by many threads.
  trait {:termination false} Store {
    method Find(key: string) returns (r: Result<Option<Stored>, Error>)
    method Save(key: string, stored: Stored) returns (r: Result<(), Error>)
    method Forget(key: string) returns (r: Result<(), Error>)
  }

  datatype Policy = Policy(
    idleSeconds: nat := 14 * 24 * 3600,     // a session ends when nobody uses it for so long,
    mostSeconds: nat := 90 * 24 * 3600,     // and after so long in any case
    remember: bool := true,                 // false: also when the browser is closed
    secure: bool := true,                   // false only for a server without HTTPS, while you try things out
    sameSite: Cookies.SameSite := Cookies.Lax)

  // ---------------------------------------------------------------- the rules

  predicate IsAlive(policy: Policy, stored: Stored, now: int) {
    now < stored.seen + policy.idleSeconds * 1000 && now < stored.began + policy.mostSeconds * 1000
  }

  // Not every request needs a write: one is enough for every hundredth of the time.
  predicate IsWorthNoting(policy: Policy, stored: Stored, now: int) {
    now >= stored.seen + policy.idleSeconds * 10
  }

  // Browsers take a cookie called __Host-... only over HTTPS, and only from this host: a neighbour such as
  // other.example.com cannot plant one.
  function CookieName(policy: Policy): string { if policy.secure then "__Host-session" else "session" }

  function TheCookie(policy: Policy, token: string): Cookies.Cookie {
    Cookies.Cookie(CookieName(policy), token, if policy.remember then Some(policy.mostSeconds) else None,
                   secure := policy.secure, sameSite := policy.sameSite)
  }

  // Hashing a random token needs no salt: nobody can guess 256 bits.
  function KeyOf(token: string): string { Hex.OfBytes(Hash.Sha256(Utf8.Encode(token))) }

  // ---------------------------------------------------------------- sessions

  // For any thread.
  class Sessions {
    const store: Store
    const policy: Policy
    constructor (store: Store, policy: Policy := Policy()) { this.store, this.policy := store, policy; }

    // A new session with this data, which is for the server only: who it is, for example. A session that the request
    // has already ends here, so that nobody goes on with a cookie from before the login.
    method Begin(request: Request, response: Response, data: string) returns (r: Result<Response, Error>) {
      var _ :- End(request, response);
      var bytes := Random.Bytes(32);
      var token := Hex.OfBytes(bytes);
      var now := Clock.Now();
      var _ :- store.Save(KeyOf(token), Stored(data, now.unixMilliseconds, now.unixMilliseconds));
      return Success(Cookies.SetCookie(response, TheCookie(policy, token)));
    }

    // The data of the session of this request, if it has one that is alive.
    method Current(request: Request) returns (r: Result<Option<string>, Error>) {
      var token := Cookies.CookieValue(request, CookieName(policy));
      if token.None? { return Success(None); }
      r := Of(token.value);
    }

    // The same for the value of the cookie: for RestServer.UserService.Identify.
    method Of(token: string) returns (r: Result<Option<string>, Error>) {
      var key := KeyOf(token);
      var found :- store.Find(key);
      if found.None? { return Success(None); }
      var now := Clock.Now();
      if !IsAlive(policy, found.value, now.unixMilliseconds) {
        var _ :- store.Forget(key);
        return Success(None);
      }
      if IsWorthNoting(policy, found.value, now.unixMilliseconds) {
        var _ :- store.Save(key, found.value.(seen := now.unixMilliseconds));
      }
      return Success(Some(found.value.data));
    }

    // Changes the data of the session. False when there is none.
    method Change(request: Request, data: string) returns (r: Result<bool, Error>) {
      var current :- Current(request);
      if current.None? { return Success(false); }
      var key := KeyOf(Cookies.CookieValue(request, CookieName(policy)).GetOr(""));
      var found :- store.Find(key);
      if found.None? { return Success(false); }
      var _ :- store.Save(key, found.value.(data := data));
      return Success(true);
    }

    // Forgets the session, here and in the browser. Nothing happens when there is none.
    method End(request: Request, response: Response) returns (r: Result<Response, Error>) {
      match Cookies.CookieValue(request, CookieName(policy)) {
        case None => return Success(response);
        case Some(token) =>
          var _ :- store.Forget(KeyOf(token));
          return Success(Cookies.ForgetCookie(response, TheCookie(policy, "")));
      }
    }
  }

  // ---------------------------------------------------------------- a store in memory

  // Sessions end with the program. When there are `most` of them and one more comes, those go that were not used for
  // the longest time.
  class Memory extends Store {
    const sessions: Shared.Variable<map<string, Stored>>
    const most: nat
    constructor (most: nat := 100_000) {
      var sessions := Shared.NewVariable<map<string, Stored>>(map[]);
      this.sessions, this.most := sessions, most;
    }

    method Find(key: string) returns (r: Result<Option<Stored>, Error>) {
      var all := sessions.Read();
      return Success(if key in all then Some(all[key]) else None);
    }

    method Save(key: string, stored: Stored) returns (r: Result<(), Error>) {
      var all := sessions.Read();
      if key !in all && |all| >= most && |all| > 0 {
        var middle := MiddleOfTimes(all);
        var _ := sessions.Update((all: map<string, Stored>) => (SeenAfter(all, middle), ()));
      }
      var _ := sessions.Update((all: map<string, Stored>) => (all[key := stored], ()));
      return Success(());
    }

    method Forget(key: string) returns (r: Result<(), Error>) {
      var _ := sessions.Update((all: map<string, Stored>) => (all - {key}, ()));
      return Success(());
    }
  }

  function SeenAfter(all: map<string, Stored>, time: int): map<string, Stored> {
    map key <- all | all[key].seen > time :: all[key]
  }

  // Between the first and the last time that a session was seen: at least one session was not seen after it.
  method MiddleOfTimes(all: map<string, Stored>) returns (time: int)
    requires |all| > 0
    ensures |SeenAfter(all, time)| < |all|
  {
    var keys := all.Keys;
    assert keys != {};
    var key :| key in keys;
    var first, last := all[key].seen, all[key].seen;
    ghost var firstKey := key;
    keys := keys - {key};
    while keys != {}
      invariant keys <= all.Keys && first <= last
      invariant firstKey in all && all[firstKey].seen == first
      decreases keys
    {
      key :| key in keys;
      keys := keys - {key};
      if all[key].seen < first { first, firstKey := all[key].seen, key; }
      if all[key].seen > last { last := all[key].seen; }
    }
    time := first + (last - first) / 2;
    var kept := SeenAfter(all, time);
    assert kept.Keys <= all.Keys - {firstKey};
    Fewer(kept.Keys, all.Keys - {firstKey});
    assert |kept| == |kept.Keys| && |all| == |all.Keys|;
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
}
