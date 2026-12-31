# Plus.Retry

Once more, a little later, for what fails only sometimes: a network, a service that is just starting.

```dafny
for attempt := 0 to 5 {
  if attempt > 0 { Retry.Wait(attempt - 1); }      // about 100 ms, then 200, 400, ... at most 10 s
  answer := client.Get(url);
  if answer.Success? { break; }
}
```

`Wait(attempt, first := 100, most := 10_000)` waits between half of `Pause(attempt, first, most)` and all of it. The part that is random matters: otherwise all who lost the same service would come back at the same moment.

Try again only what does no harm when it happens twice: a request may have arrived, and only its answer was lost.
