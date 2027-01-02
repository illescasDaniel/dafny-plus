// QR codes. The golden codes are equal to those of segno for the same version, level and mask, and zxing reads them.
module PlusQrTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Qr
  import Plus.Utf8

  // '#' is a dark module.
  function Picture(rows: seq<string>): seq<bool> {
    if |rows| == 0 then []
    else seq(|rows[0]|, i requires 0 <= i < |rows[0]| => rows[0][i] == '#') + Picture(rows[1..])
  }

  method {:test} test_given_text_when_encoded_then_modules_are_those_of_version_1_at_level_medium()
  {
    // given
    var bytes := Utf8.Encode("SpaceMaker");
    // when
    var code := Encode(bytes);
    // then
    var golden := [
      "#######....#..#######",
      "#.....#..#..#.#.....#",
      "#.###.#.#...#.#.###.#",
      "#.###.#.###...#.###.#",
      "#.###.#.##.##.#.###.#",
      "#.....#.#.#.#.#.....#",
      "#######.#.#.#.#######",
      "........#####........",
      "#.#####..##.#.#####..",
      "####........#.###.###",
      ".##..##..#.#.##...##.",
      "#..###.##....#...####",
      "..###.####.#..##.....",
      "........#..###.##.##.",
      "#######...#.##...###.",
      "#.....#.#.####...##.#",
      "#.###.#.##..###.#...#",
      "#.###.#.#...#..#..#..",
      "#.###.#.##.#..#..#...",
      "#.....#..........##..",
      "#######.#.##.......#."
    ];
    expect code.Some? && code.value.size == 21, "version 1";
    expect code.value.dark == Picture(golden), "modules";
  }

  method {:test} test_given_address_when_encoded_at_level_low_then_modules_are_the_golden_ones()
  {
    // given
    var bytes := Utf8.Encode("http://10.0.0.5");
    // when
    var code := Encode(bytes, Low);
    // then
    var golden := [
      "#######....##.#######",
      "#.....#...#.#.#.....#",
      "#.###.#...###.#.###.#",
      "#.###.#.#.###.#.###.#",
      "#.###.#.##.#..#.###.#",
      "#.....#..#..#.#.....#",
      "#######.#.#.#.#######",
      ".....................",
      "##...###...#....##...",
      "...###..#.....##.###.",
      "......#####.##.#..##.",
      ".##..#..#...#..####..",
      "##.####.#..##......#.",
      "........#..#....###.#",
      "#######.###.#..#..##.",
      "#.....#.#.....##.###.",
      "#.###.#...##..#.##.##",
      "#.###.#...#..##.#.#..",
      "#.###.#..#.###.######",
      "#.....#.##..#...#.#..",
      "#######.#...######.#."
    ];
    expect code.Some? && code.value.size == 21, "version 1";
    expect code.value.dark == Picture(golden), "modules";
  }

  method {:test} test_given_lengths_at_the_borders_when_encoded_then_the_smallest_version_is_taken()
  {
    // given: the most bytes of versions 1, 9, 10 and 40 at level Low, and one more (table 7 of the standard)
    var cases: seq<(nat, Option<nat>)> :=
      [(0, Some(21)), (17, Some(21)), (18, Some(25)), (230, Some(53)), (231, Some(57)), (2953, Some(177)), (2954, None)];
    for i := 0 to |cases| {
      var (length, size) := cases[i];
      // when
      var code := Encode(seq(length, _ => 97 as uint8), Low);
      // then
      var got := if code.Some? then Some(code.value.size) else None;
      expect got == size, "size for the length";
    }
  }

  method {:test} test_given_each_level_when_asked_for_capacity_then_version_40_holds_the_standard_amount()
  {
    // given: the largest version
    // when
    var capacities := [Capacity(40, Low), Capacity(40, Medium), Capacity(40, Quartile), Capacity(40, High)];
    // then
    expect capacities == [2953, 2331, 1663, 1273], "capacities";
  }

  method {:test} test_given_runs_across_a_row_end_when_drawn_then_each_row_has_its_own_outline()
  {
    // given: two dark modules at the end of the first row and two at the start of the second
    var code := Code(21, seq(441, i => 19 <= i < 23));
    // when
    var svg := ToSvg(code);
    // then
    expect svg ==
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"232\" height=\"232\" viewBox=\"0 0 29 29\"" +
      " shape-rendering=\"crispEdges\"><rect width=\"29\" height=\"29\" fill=\"#fff\"/>" +
      "<path fill=\"#000\" d=\"M23 4h2v1h-2zM4 5h2v1h-2z\"/></svg>", "svg";
  }

  method {:test} test_given_each_pair_of_bytes_when_multiplied_then_the_product_has_the_laws_of_the_field()
  {
    // given: every first factor, and factors of each kind
    var others: seq<bv8> := [0, 1, 2, 3, 0x1D, 0x80, 0xFF];
    for a := 0 to 256 {
      for i := 0 to |others| {
        // when / then: x * 1 is x, and the order does not matter
        var x := (a as uint8) as bv8;
        expect Times(x, others[i]) == Times(others[i], x), "commutes";
        expect Times(x, 1) == x, "one";
        expect Times(x, 0) == 0, "zero";
        expect Times(x, 2) == Double(x), "two";
      }
    }
  }

  method {:test} test_given_too_many_bytes_when_encoded_then_there_is_no_code()
  {
    // given: one more than version 40 holds, at each level
    var levels := [Low, Medium, Quartile, High];
    var lengths := [2954, 2332, 1664, 1274];
    for i := 0 to 4 {
      // when
      var code := Encode(seq(lengths[i], _ => 0 as uint8), levels[i]);
      // then
      expect code.None?, "too long";
    }
  }
}
