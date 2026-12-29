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
    // Changes what is there. False, and nothing is saved, when there is nothing under this key: a logout at the same moment has the last word.
    method Renew(key: string, stored: Stored) returns (r: Result<bool, Error>)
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
        var isThere :- store.Renew(key, found.value.(seen := now.unixMilliseconds));
        if !isThere { return Success(None); }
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
      r := store.Renew(key, found.value.(data := data));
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

  // Two halves: when the young one is full, it becomes the old one, and what was in the old one is gone. So nobody ever
  // has to look through all the sessions. None: forgotten; it hides what the old half may still have.
  datatype Kept = Kept(young: map<string, Option<Stored>>, aged: map<string, Option<Stored>>)
  {
    function Find(key: string): Option<Stored> {
      if key in young then young[key] else if key in aged then aged[key] else None
    }

    function Put(key: string, stored: Option<Stored>, half: nat): Kept {
      if key in young || |young| < half then this.(young := young[key := stored]) else Kept(map[key := stored], young)
    }

    // A session that is used becomes young again.
    function Used(key: string, half: nat): Kept { if key in young then this else Put(key, Find(key), half) }

    ghost predicate Fits(half: nat) { |young| <= half && |aged| <= half }
  }

  lemma PutIsFound(kept: Kept, key: string, stored: Option<Stored>, half: nat, other: string)
    ensures kept.Put(key, stored, half).Find(key) == stored
    // Nothing else changes; except that a session may go that was not used since the last time a half was full.
    ensures other != key && (other in kept.young || |kept.young| < half) ==>
              kept.Put(key, stored, half).Find(other) == kept.Find(other)
  {}

  lemma MemoryHasALimit(kept: Kept, key: string, stored: Option<Stored>, half: nat)
    requires kept.Fits(half) && half > 0
    ensures kept.Put(key, stored, half).Fits(half) && kept.Used(key, half).Fits(half)
  {}

  // Sessions end with the program. There are never more than `most` (or 2): when more come, those go that were not used
  // for a long time. Whoever was among the last `most / 2` that were used stays.
  class Memory extends Store {
    const sessions: Shared.Variable<Kept>
    const half: nat
    constructor (most: nat := 100_000) {
      var sessions := Shared.NewVariable(Kept(map[], map[]));
      this.sessions, this.half := sessions, if most < 2 then 1 else most / 2;
    }

    method Find(key: string) returns (r: Result<Option<Stored>, Error>) {
      var kept := sessions.Read();
      var found := kept.Find(key);
      if found.Some? && key !in kept.young {
        var half := half;
        var _ := sessions.Update((kept: Kept) => (kept.Used(key, half), ()));
      }
      return Success(found);
    }

    method Save(key: string, stored: Stored) returns (r: Result<(), Error>) {
      var half := half;
      var _ := sessions.Update((kept: Kept) => (kept.Put(key, Some(stored), half), ()));
      return Success(());
    }

    method Renew(key: string, stored: Stored) returns (r: Result<bool, Error>) {
      var half := half;
      var isThere := sessions.Update((kept: Kept) => if kept.Find(key).None? then (kept, false) else (kept.Put(key, Some(stored), half), true));
      return Success(isThere);
    }

    method Forget(key: string) returns (r: Result<(), Error>) {
      var half := half;
      var _ := sessions.Update((kept: Kept) => (if kept.Find(key).None? then kept else kept.Put(key, None, half), ()));
      return Success(());
    }
  }
}
