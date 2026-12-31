<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-redis</h1>

<p align="center"><b>A cache, counters, locks, queues and messages, in Redis or Valkey.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-redis/tests/ReadmeTests.dfy -->
```dafny
var _ :- Redis.Store(cache, "note:7", NoteSchema(), note, seconds := Some(60));   // any type with a schema
var there :- Redis.Load(cache, "note:7", NoteSchema());                           // None when it is not there any more

var allowed :- Redis.Allow(cache, "login:" + address, 10, 60);                    // 10 times in a minute, for all programs together
var reply :- cache.Do(["ZADD", "scores", "5", name]);                             // every other command
```

`cache` is of `Redis.Open("redis://localhost:6379")`. The other methods have the names that one expects: `Get`, `Set`, `Increase`, `Publish`.

## Good to know

- **Whatever is in a value, it stays a value**: commands are sent as parts with their lengths, so texts of users need no care.
- **Fast**: it speaks to the server itself, without a library. See the [measurements](../../docs/benchmarks.md).
- **It survives its server**: calls fail at once while that is away, and work again as soon as it is back. `Cached` goes on without it.
- **A lock here saves work, but does not guard money.** That is for a transaction of a [database](../plus-db/README.md).
- **Not for a cluster** whose servers divide the keys between them.

All details: [Redis](src/Redis.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
