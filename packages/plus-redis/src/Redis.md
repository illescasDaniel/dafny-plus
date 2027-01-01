# Plus.Redis

[Redis](https://redis.io), [Valkey](https://valkey.io) and all that speak like them: a cache, counters, locks, queues, and messages between programs.

```dafny
var cache :- Redis.Open("redis://localhost:6379");

var _ :- cache.Set("greeting", "hello", seconds := Some(60));
var text :- cache.Get("greeting");                       // None when it is not there, or not any more
var visits :- cache.Increase("visits");
var reply :- cache.Do(["ZADD", "scores", "5", "Ana"]);   // every other command
```

`Open` connects at once: a server that is not there is a `Failure`, after 5 seconds at most.

| Address | |
|---|---|
| `redis://localhost:6379` | without a password |
| `redis://:password@host:6379/2`, `redis://user:password@host` | `%40` for an `@` in a password; the number is that of the database |
| `rediss://...` | with TLS. The certificate has to be for the name of the host, and of an authority that the system knows |
| `rediss://...?sslrootcert=/path/ca.pem` | of an authority of your own |

## Values

- `Get`, `Set`, `GetAll`, `Delete`, `Exists`, `Expire`, `Increase`. Texts travel as UTF-8; `GetBytes` and `SetBytes` are for everything else.
- `SetNew` only sets what is not there yet: of several programs that try at once, one gets `true`.
- `Store(cache, key, schema, value)` and `Load(cache, key, schema)` keep any type that has a [schema](../../plus-core/src/Schema.md), as JSON.
- `Cached(cache, key, schema, seconds, source)` takes the value from the cache, or asks `source` and keeps what it says. When Redis is away, `source` is asked every time.

## Every other command

`Do` takes the name and the arguments, each as one text. **Whatever is in an argument, it stays one argument**, so texts of users need no quotes and no care. The answer is `Nothing`,
`Number`, `Text` or `List`.

- A command that waits, such as `BLPOP` for a queue, needs a longer `timeoutMilliseconds` than it waits itself.
- `DoAll(commands)` sends many in one journey: 100,000 in about 0.1 s. With `together := true` no other program's commands come in between.
- What would change the connection for others (`SELECT`, `SUBSCRIBE`, `MULTI`, ...) is a `WrongCommand`.

## Limits and locks

```dafny
var allowed :- Redis.Allow(cache, "login:" + address, 10, 60);      // 10 times in a minute, for all programs together
if !allowed { return TooMany; }

var lock :- Redis.TryLock(cache, "report", seconds := 30);
if lock.Some? {
  ...
  var _ := Redis.Unlock(cache, lock.value);
}
```

A lock ends by itself, so a program that stops does not hold it for ever; `Extend` makes it longer. `Unlock` only opens one's own. Redis can forget a lock when its server fails. So use it to
save work, not where two at once would do harm: that is for a transaction of a [database](../../plus-db/README.md).

## Messages

`Publish(channel, text)` is heard by all who listen at that moment; nobody keeps it for later. `Subscribe(channel)` gives a `Subscription`, whose `Next(milliseconds)` returns the next
message. When the connection breaks, `Next` says `NoConnection` once, since messages may be lost, and the call after it listens anew.

## Good to know

- One `Database` is for the whole program. Each call has a connection of its own while it lasts, and these are kept: there are as many as threads that ask at the same time.
- When the server goes away, calls fail with `NoConnection` at once, and work again as soon as it is back. After `NoConnection` or `Timeout` nobody knows whether the command was done.
- Not for a cluster, where servers divide the keys between them. A service that offers one address for its cluster works.

The protocol is written in C# here (`RedisExterns.cs`, RESP 2) over the connections of [Tcp](../../plus-sys/src/Tcp.md): no library is needed, and it is
[several times faster](../../../docs/benchmarks.md) than the usual one of .NET.
