// Plus.Checks: an `expect` that says what it found. For tests.
module Plus.Checks {
  // `expect found == wanted` says only that it is not so, and in which line.
  method Equal<T(==)>(found: T, wanted: T) {
    if found != wanted { print "found  ", found, "\nwanted ", wanted, "\n"; }
    expect found == wanted;
  }
}
