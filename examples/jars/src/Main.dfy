// jars: a budget in six jars. Every line of it is Dafny, also the page in the window.
module Main_ {
  import opened JarsCalls
  import JarsCallsDerived
  import opened Plus.Desktop

  method Main()
    decreases *
  {
    Start(Options("Jars", width := 1000, height := 760, minWidth := 640, minHeight := 520, data := "jars"), JarsCallsDerived.Calls(), page := "page", menu := Menu());
  }
}
