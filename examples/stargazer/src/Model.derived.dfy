// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module LogModelDerived {
  import opened Std.Wrappers
  import opened LogModel
  import S = Plus.Schema
  import T = Plus.Tables

  function ObservationSchema(): S.Schema<Observation> {
    S.Object6(
      "Observation",
      S.Required("id", S.Nats(), (x: Observation) => x.id),
      S.Required("name", S.Strings(), (x: Observation) => x.name),
      S.Required("note", S.Strings(), (x: Observation) => x.note),
      S.Required("azimuth", S.Nats(), (x: Observation) => x.azimuth),
      S.Required("altitude", S.Nats(), (x: Observation) => x.altitude),
      S.Required("seen", S.Times(), (x: Observation) => x.seen),
      (id, name, note, azimuth, altitude, seen) => Observation.Observation(id, name, note, azimuth, altitude, seen))
  }

  lemma ObservationSchemaIsCorrect()
    ensures S.Correct(ObservationSchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("note", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("note", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("azimuth", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("azimuth", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("altitude", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("altitude", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("seen", S.Times(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OneIsCorrect("seen", S.Times(), Option.None, "");
    }
    S.Object6IsCorrect(
      "Observation",
      S.Required("id", S.Nats(), (x: Observation) => x.id),
      S.Required("name", S.Strings(), (x: Observation) => x.name),
      S.Required("note", S.Strings(), (x: Observation) => x.note),
      S.Required("azimuth", S.Nats(), (x: Observation) => x.azimuth),
      S.Required("altitude", S.Nats(), (x: Observation) => x.altitude),
      S.Required("seen", S.Times(), (x: Observation) => x.seen),
      (id, name, note, azimuth, altitude, seen) => Observation.Observation(id, name, note, azimuth, altitude, seen));
  }

  const ObservationId := T.Col("observations", "id", T.Nats()).Generated()
  const ObservationName := T.Col("observations", "name", T.Texts())
  const ObservationNote := T.Col("observations", "note", T.Texts())
  const ObservationAzimuth := T.Col("observations", "azimuth", T.Nats())
  const ObservationAltitude := T.Col("observations", "altitude", T.Nats())
  const ObservationSeen := T.Col("observations", "seen", T.Ints())
  const Observations: T.Table<Observation> := T.Table6(
    "observations",
    ObservationId.From((x: Observation) => x.id),
    ObservationName.From((x: Observation) => x.name),
    ObservationNote.From((x: Observation) => x.note),
    ObservationAzimuth.From((x: Observation) => x.azimuth),
    ObservationAltitude.From((x: Observation) => x.altitude),
    ObservationSeen.From((x: Observation) => x.seen),
    (id, name, note, azimuth, altitude, seen) => Observation.Observation(id, name, note, azimuth, altitude, seen))

  lemma ObservationsIsCorrect()
    ensures T.CorrectFields(Observations.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table6IsCorrect(
      "observations",
      ObservationId.From((x: Observation) => x.id),
      ObservationName.From((x: Observation) => x.name),
      ObservationNote.From((x: Observation) => x.note),
      ObservationAzimuth.From((x: Observation) => x.azimuth),
      ObservationAltitude.From((x: Observation) => x.altitude),
      ObservationSeen.From((x: Observation) => x.seen),
      (id, name, note, azimuth, altitude, seen) => Observation.Observation(id, name, note, azimuth, altitude, seen));
  }

  function NewObservationSchema(): S.Schema<NewObservation> {
    S.Object4(
      "NewObservation",
      S.Required("name", S.StringsBetween(1, 80), (x: NewObservation) => x.name),
      S.Required("note", S.StringsBetween(0, 2000), (x: NewObservation) => x.note),
      S.Required("azimuth", S.NatsBetween(0, 359), (x: NewObservation) => x.azimuth),
      S.Required("altitude", S.NatsBetween(0, 90), (x: NewObservation) => x.altitude),
      (name, note, azimuth, altitude) => NewObservation.NewObservation(name, note, azimuth, altitude))
  }

  lemma NewObservationSchemaIsCorrect()
    ensures S.Correct(NewObservationSchema())
  {
    assert S.CorrectFields(S.One("name", S.StringsBetween(1, 80), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 80);
      S.OneIsCorrect("name", S.StringsBetween(1, 80), Option.None, "");
    }
    assert S.CorrectFields(S.One("note", S.StringsBetween(0, 2000), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 0, 2000);
      S.OneIsCorrect("note", S.StringsBetween(0, 2000), Option.None, "");
    }
    assert S.CorrectFields(S.One("azimuth", S.NatsBetween(0, 359), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(0, 359);
      S.OneIsCorrect("azimuth", S.NatsBetween(0, 359), Option.None, "");
    }
    assert S.CorrectFields(S.One("altitude", S.NatsBetween(0, 90), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(0, 90);
      S.OneIsCorrect("altitude", S.NatsBetween(0, 90), Option.None, "");
    }
    S.Object4IsCorrect(
      "NewObservation",
      S.Required("name", S.StringsBetween(1, 80), (x: NewObservation) => x.name),
      S.Required("note", S.StringsBetween(0, 2000), (x: NewObservation) => x.note),
      S.Required("azimuth", S.NatsBetween(0, 359), (x: NewObservation) => x.azimuth),
      S.Required("altitude", S.NatsBetween(0, 90), (x: NewObservation) => x.altitude),
      (name, note, azimuth, altitude) => NewObservation.NewObservation(name, note, azimuth, altitude));
  }

  function DrawingSchema(): S.Schema<Drawing> {
    S.Object3(
      "Drawing",
      S.Required("webgl", S.Strings(), (x: Drawing) => x.webgl),
      S.Required("webgpu", S.Strings(), (x: Drawing) => x.webgpu),
      S.Required("software", S.Bools(), (x: Drawing) => x.software),
      (webgl, webgpu, software) => Drawing.Drawing(webgl, webgpu, software))
  }

  lemma DrawingSchemaIsCorrect()
    ensures S.Correct(DrawingSchema())
  {
    assert S.CorrectFields(S.One("webgl", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("webgl", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("webgpu", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("webgpu", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("software", S.Bools(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("software", S.Bools(), Option.None, "");
    }
    S.Object3IsCorrect(
      "Drawing",
      S.Required("webgl", S.Strings(), (x: Drawing) => x.webgl),
      S.Required("webgpu", S.Strings(), (x: Drawing) => x.webgpu),
      S.Required("software", S.Bools(), (x: Drawing) => x.software),
      (webgl, webgpu, software) => Drawing.Drawing(webgl, webgpu, software));
  }
}
