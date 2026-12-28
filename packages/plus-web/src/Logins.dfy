// Plus.Logins: who is logged in, kept in the database, as plans. The browser gets a cookie with 256 random bits; the table
// has only their SHA-256 digest, so somebody who reads it cannot be anybody. The rules are those of Plus.Http.Sessions.
//
//   App(..., migrations := Logins.Migrations + ..., login := Some(WhoIs), cookie := Some(Logins.CookieName(Policy)))
//
//   function WhoIs(token: string): Plan<Option<string>> { Logins.UserOf(token, Policy) }
//
//   Post("/session", Input1(Body(Passwords()), LogIn)).Responds(204, "", Logins.WithCookie(Policy))
//   function LogIn(...): Plan<string> { ... Logins.Begin(user, Policy) ... }
module Plus.Logins {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Http.Message
  import opened Plans
  import opened Tables
  import opened Http.Sessions
  import Rules = Http.Sessions
  import Cookies = Http.Cookies
  import Db
  import Hex
  import Rest
  import S = Schema

  // `key` is the digest of the token. Times are in milliseconds since 1970.
  datatype Row = Row(key: string, stored: Stored)

  const Key := Col("logins", "key", Texts()).Key()
  const User := Col("logins", "user", Texts())
  const Began := Col("logins", "began", Ints())
  const Seen := Col("logins", "seen", Ints())
  const Logins: Table<Row> := Table4("logins",
    Key.From((row: Row) => row.key),
    User.From((row: Row) => row.stored.data),
    Began.From((row: Row) => row.stored.began),
    Seen.From((row: Row) => row.stored.seen),
    make := (key, user, began, seen) => Row(key, Stored(user, began, seen)))

  const Migrations := [
    Db.Migration("logins", [CreateStatement(Logins)]),
    Db.Migration("logins-indexes", [IndexStatement("logins_by_seen", "logins", [Seen.About()]),
                                    IndexStatement("logins_by_user", "logins", [User.About()])])]

  function CookieName(policy: Policy): string { Rules.CookieName(policy) }

  // The token of a new login, for the user alone. `before` is the token that this browser had until now, if any: nobody goes
  // on with a cookie from before. Now and then it also does a Sweep: not every time, as then people who log in at the same moment
  // would be in each other's way.
  function Begin(user: string, policy: Policy, before: Option<string> := None): Plan<string> {
    End(before).And(
    Now().Then((now: int) =>
    RandomBytes(1).Then((chance: seq<uint8>) =>
    (if chance <= [3] then Sweep(policy) else Done(0)).And(
    RandomBytes(32).Then((bytes: seq<uint8>) =>
    var token := Hex.OfBytes(bytes);
    Insert(Logins, Row(KeyOf(token), Stored(user, now, now))).As(token))))))
  }

  // Forgets the logins that nobody used for too long, and says how many. They were no good any more: this only makes room.
  function Sweep(policy: Policy): Plan<nat> {
    Now().Then((now: int) => DeleteWhere(Logins, Seen.AtMost(now - policy.idleSeconds * 1000)))
  }

  // Whose token this is, if its login is still good: for Web.App.login.
  function UserOf(token: string, policy: Policy): Plan<Option<string>> {
    First(Logins.Where(Key.Is(KeyOf(token)))).Then((found: Option<Row>) =>
    if found.None? then Done(None)
    else
      Now().Then((now: int) =>
      if !IsAlive(policy, found.value.stored, now) then Done(None)
      else if !IsWorthNoting(policy, found.value.stored, now) then Done(Some(found.value.stored.data))
      else Change(Logins, [Seen.To(now)], Key.Is(found.value.key)).As(Some(found.value.stored.data))))
  }

  // Logs out. Nothing happens without a token.
  function End(token: Option<string>): Plan<()> {
    if token.None? then Done(()) else DeleteWhere(Logins, Key.Is(KeyOf(token.value))).As(())
  }

  // Ends all logins of a user: for a new password, or when the account goes.
  function EndAll(user: string): Plan<()> { DeleteWhere(Logins, User.Is(user)).As(()) }

  // The token that the browser sent, as an input.
  function TokenInput(policy: Policy): Rest.Input<Option<string>> { Rest.OptionalCookie(CookieName(policy), S.Strings()) }

  // Responses that give the browser its cookie, and take it away: for Web.Route.Responds.
  function WithCookie(policy: Policy): string -> Response {
    (token: string) => Cookies.SetCookie(Rest.NoContent(), TheCookie(policy, token))
  }

  function WithoutCookie(policy: Policy): (()) -> Response {
    (_: ()) => Cookies.ForgetCookie(Rest.NoContent(), TheCookie(policy, ""))
  }
}
