// Plus.Retry: once more, a little later, for what fails only sometimes: a network, a service that is just starting.
//
//   for attempt := 0 to 5 {
//     answer := client.Get(url);
//     if answer.Success? { break; }
//     Retry.Wait(attempt);
//   }
//
// Each wait is twice as long as the one before, and a part of it is random: otherwise all who lost the same service would come back at the same moment.
module Plus.Retry {
  import Clock
  import Random

  // How long at most: 100, 200, 400, ... and never more than `most`.
  function Pause(attempt: nat, first: nat := 100, most: nat := 10_000): (milliseconds: nat)
    ensures milliseconds <= most
    decreases attempt
  {
    if first >= most then most else if attempt == 0 then first else if first == 0 then 0 else Pause(attempt - 1, 2 * first, most)
  }

  // Between half of Pause and all of it.
  method Wait(attempt: nat, first: nat := 100, most: nat := 10_000) {
    var pause := Pause(attempt, first, most);
    var part := Random.Below(pause / 2 + 1);
    Clock.Sleep(pause - part);
  }
}
