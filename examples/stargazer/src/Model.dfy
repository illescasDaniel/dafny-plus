// What is written down. The notes in {: } are for `derive`, which writes Model.derived.dfy from them.
module LogModel {
  datatype
    {:json}
    {:table "observations"}
  Observation = Observation(
    {:generated}
    id: nat,

    name: string,
    note: string,
    azimuth: nat,      // degrees, from north over east
    altitude: nat,     // degrees above the horizon

    {:time}
    seen: int)

  datatype {:json} NewObservation = NewObservation(
    {:between 1, 80}
    name: string,

    {:between 0, 2000}
    note: string,

    {:between 0, 359}
    azimuth: nat,

    {:between 0, 90}
    altitude: nat)

  // What the sky is drawn with. "" for what is not there.
  datatype {:json} Drawing = Drawing(webgl: string, webgpu: string, software: bool)
}
