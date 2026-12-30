module Notes {
  import opened Std.Wrappers

  datatype {:json} Note = Note(title: string, done: bool, stars: Option<int>)
}
