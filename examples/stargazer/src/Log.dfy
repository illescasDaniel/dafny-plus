// The logbook: the same endpoints that a web service would have.
module Log {
  import opened LogModel
  import opened LogModelDerived
  import opened Plus.Plans
  import opened Plus.Rest
  import opened Plus.Schema
  import opened Plus.Tables
  import opened Plus.Web
  import Plus.Db

  function Newest(): Plan<seq<Observation>> { All(Observations.OrderBy(ObservationId.Descending())) }

  function Read(id: nat): Plan<Observation> { Find(Observations.Where(ObservationId.Is(id)), "This observation is not in the logbook.") }

  function Add(it: NewObservation): Plan<Observation> {
    Now().Then((now: int) => Insert(Observations, Observation(0, it.name, it.note, it.azimuth, it.altitude, now)))
  }

  function Remove(id: nat): Plan<()> { MustChange(DeleteWhere(Observations, ObservationId.Is(id)), "This observation is not in the logbook.") }

  const LogApp := App("Stargazer", "1.0", [
    Get("/observations", NoInput(Newest())).Returns(ListOf(ObservationSchema())),
    Post("/observations", Body(NewObservationSchema()).To(Add)).Returns(ObservationSchema(), 201),
    Get("/observations/{id}", Path("id", Ids()).To(Read)).Returns(ObservationSchema()).AnswersOnly(404),
    Delete("/observations/{id}", Path("id", Ids()).To(Remove)).ReturnsNothing().AnswersOnly(404)],
    [Db.Migration("observations", [CreateStatement(Observations)])])
}
