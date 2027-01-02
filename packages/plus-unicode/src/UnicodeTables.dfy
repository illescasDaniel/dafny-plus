// Made by scripts/make-unicode.py. Do not change it by hand.
// From the Unicode Character Database, version 17.0.0. Copyright 1991-2027 Unicode, Inc., under the Unicode License V3: https://www.unicode.org/license.txt
// Trees of `if`s, which need no memory: scripts/make-unicode.py says why.
module Plus.UnicodeTables {
  import opened Std.BoundedInts

  function IsMarkFrom0000(c: uint32): bool
  {
    if c < 0x6DF then if c < 0x5C6 then if c < 0x5BE then if c < 0x483 then if c < 0x370 then c >= 0x300 else false else if c < 0x591 then c < 0x488 else
    true else if c < 0x5C3 then if c < 0x5C2 then if c < 0x5BF then false else c % 2 == 1 else true else c >= 0x5C4 else if c < 0x660 then if c < 0x610 then
    c == 0x5C7 else if c < 0x64B then c < 0x61B else true else if c < 0x6D6 then c == 0x670 else c < 0x6DD else if c < 0x7B1 then if c < 0x711 then if
    c < 0x6E9 then if c < 0x6E7 then c < 0x6E5 else true else if c < 0x6EE then c >= 0x6EA else false else if c < 0x74B then if c < 0x730 then c < 0x712 else
    true else c >= 0x7A6 else if c < 0x81A then if c < 0x7FD then if c < 0x7F4 then c >= 0x7EB else false else if c < 0x816 then c < 0x7FE else true else if
    c < 0x825 then if c < 0x824 then c >= 0x81B else false else c < 0x828
  }

  function IsMarkFrom0829(c: uint32): bool
  {
    if c < 0x9BC then if c < 0x93D then if c < 0x8CA then if c < 0x85C then if c < 0x859 then c < 0x82E else true else if c < 0x8A0 then c >= 0x897 else
    false else if c < 0x903 then c != 0x8E2 else if c < 0x93A then false else c % 2 == 0 else if c < 0x958 then if c < 0x94D then if c < 0x949 then
    c >= 0x941 else false else if c < 0x951 then c < 0x94E else true else if c < 0x981 then if c < 0x964 then c >= 0x962 else false else c < 0x982 else if
    c < 0xA03 then if c < 0x9E2 then if c < 0x9C5 then if c < 0x9C1 then c < 0x9BD else true else c == 0x9CD else if c < 0x9FF then if c < 0x9FE then
    c < 0x9E4 else true else c >= 0xA01 else if c < 0xA49 then if c < 0xA41 then c == 0xA3C else if c < 0xA47 then c < 0xA43 else true else if c < 0xA51 then
    if c < 0xA4E then c >= 0xA4B else false else c < 0xA52
  }

  function IsMarkFrom0A70(c: uint32): bool
  {
    if c < 0xB3F then if c < 0xAC9 then if c < 0xABC then if c < 0xA76 then if c < 0xA75 then c < 0xA72 else true else if c < 0xA83 then c >= 0xA81 else
    false else if c < 0xAC6 then if c < 0xAC1 then c < 0xABD else true else c >= 0xAC7 else if c < 0xB00 then if c < 0xAE2 then c == 0xACD else if c < 0xAFA
    then c < 0xAE4 else true else if c < 0xB3C then c == 0xB01 else c < 0xB3D else if c < 0xB83 then if c < 0xB55 then if c < 0xB45 then c != 0xB40 else
    c == 0xB4D else if c < 0xB64 then if c < 0xB62 then c < 0xB57 else true else c >= 0xB82 else if c < 0xC01 then if c < 0xBCD then c == 0xBC0 else if
    c < 0xC00 then c < 0xBCE else true else if c < 0xC3C then c == 0xC04 else c < 0xC3D
  }

  function IsMarkFrom0C3E(c: uint32): bool
  {
    if c < 0xD02 then if c < 0xCBC then if c < 0xC55 then if c < 0xC49 then if c < 0xC46 then c < 0xC41 else true else if c < 0xC4E then c >= 0xC4A else
    false else if c < 0xC64 then if c < 0xC62 then c < 0xC57 else true else c == 0xC81 else if c < 0xCCC then if c < 0xCC0 then if c < 0xCBF then c < 0xCBD
    else true else c == 0xCC6 else if c < 0xCE4 then if c < 0xCE2 then c < 0xCCE else true else c >= 0xD00 else if c < 0xDCA then if c < 0xD4E then if
    c < 0xD41 then if c < 0xD3D then c >= 0xD3B else false else if c < 0xD4D then c < 0xD45 else true else if c < 0xD81 then if c < 0xD64 then c >= 0xD62
    else false else c < 0xD82 else if c < 0xE31 then if c < 0xDD5 then if c < 0xDD2 then c < 0xDCB else true else c == 0xDD6 else if c < 0xE3B then if
    c < 0xE34 then c < 0xE32 else true else c >= 0xE47
  }

  function IsMarkFrom0E4F(c: uint32): bool
  {
    if c < 0xFC7 then if c < 0xF71 then if c < 0xECF then if c < 0xEB4 then c == 0xEB1 else if c < 0xEC8 then c < 0xEBD else true else if c < 0xF35 then if
    c < 0xF1A then c >= 0xF18 else false else if c < 0xF3A then c % 2 == 1 else false else if c < 0xF8D then if c < 0xF85 then c != 0xF7F else if c < 0xF88
    then c >= 0xF86 else false else if c < 0xFBD then c != 0xF98 else c >= 0xFC6 else if c < 0x105E then if c < 0x103B then if c < 0x1032 then if c < 0x1031
    then c >= 0x102D else false else c != 0x1038 else if c < 0x1058 then if c < 0x103F then c >= 0x103D else false else c < 0x105A else if c < 0x1085 then if
    c < 0x1075 then if c < 0x1071 then c < 0x1061 else true else c == 0x1082 else if c < 0x108E then if c < 0x108D then c < 0x1087 else true else c >= 0x109D
  }

  function IsMarkFrom109E(c: uint32): bool
  {
    if c < 0x180F then if c < 0x17B6 then if c < 0x1734 then if c < 0x1712 then if c < 0x1360 then c >= 0x135D else false else if c < 0x1732 then c < 0x1715
    else true else if c < 0x1772 then if c < 0x1754 then c >= 0x1752 else false else if c < 0x17B4 then c < 0x1774 else true else if c < 0x17D4 then if
    c < 0x17C6 then if c < 0x17BE then c >= 0x17B7 else false else if c < 0x17C9 then c < 0x17C7 else true else if c < 0x180B then c == 0x17DD else
    c < 0x180E else if c < 0x1933 then if c < 0x1920 then if c < 0x1887 then if c < 0x1885 then c < 0x1810 else true else c == 0x18A9 else if c < 0x1929 then
    if c < 0x1927 then c < 0x1923 else true else c >= 0x1932 else if c < 0x1A1C then if c < 0x1A17 then if c < 0x193C then c >= 0x1939 else false else if
    c < 0x1A1B then c < 0x1A19 else true else if c < 0x1A58 then c == 0x1A56 else c < 0x1A5F
  }

  function IsMarkFrom1A60(c: uint32): bool
  {
    if c < 0x1B42 then if c < 0x1ADE then if c < 0x1A7F then if c < 0x1A6D then if c < 0x1A65 then if c < 0x1A63 then c % 2 == 0 else false else true else if
    c < 0x1A7D then c >= 0x1A73 else false else if c < 0x1ABE then if c < 0x1AB0 then c < 0x1A80 else true else c >= 0x1ABF else if c < 0x1B35 then if
    c < 0x1B00 then if c < 0x1AEC then c >= 0x1AE0 else false else if c < 0x1B34 then c < 0x1B04 else true else if c < 0x1B3C then if c < 0x1B3B then
    c >= 0x1B36 else false else c < 0x1B3D else if c < 0x1BAE then if c < 0x1BA2 then if c < 0x1B74 then if c < 0x1B6B then c < 0x1B43 else true else if
    c < 0x1B82 then c >= 0x1B80 else false else if c < 0x1BAA then if c < 0x1BA8 then c < 0x1BA6 else true else c >= 0x1BAB else if c < 0x1BEE then if
    c < 0x1BE8 then c == 0x1BE6 else if c < 0x1BED then c < 0x1BEA else true else if c < 0x1C2C then if c < 0x1BF2 then c >= 0x1BEF else false else
    c < 0x1C34
  }

  function IsMarkFrom1C36(c: uint32): bool
  {
    if c < 0x2CF2 then if c < 0x1CF8 then if c < 0x1CE2 then if c < 0x1CD3 then if c < 0x1CD0 then c < 0x1C38 else true else if c < 0x1CE1 then c >= 0x1CD4
    else false else if c < 0x1CEE then if c < 0x1CED then c < 0x1CE9 else true else c == 0x1CF4 else if c < 0x20E1 then if c < 0x1E00 then if c < 0x1DC0 then
    c < 0x1CFA else true else if c < 0x20DD then c >= 0x20D0 else false else if c < 0x20F1 then if c < 0x20E5 then c < 0x20E2 else true else c >= 0x2CEF else
    if c < 0xA674 then if c < 0x302E then if c < 0x2DE0 then c == 0x2D7F else if c < 0x302A then c < 0x2E00 else true else if c < 0xA66F then if c < 0x309B
    then c >= 0x3099 else false else c < 0xA670 else if c < 0xA802 then if c < 0xA6A0 then if c < 0xA69E then c < 0xA67E else true else if c < 0xA6F2 then
    c >= 0xA6F0 else false else if c < 0xA807 then if c < 0xA806 then c < 0xA803 else true else c >= 0xA80B
  }

  function IsMarkFromA80C(c: uint32): bool
  {
    if c < 0xA9BE then if c < 0xA926 then if c < 0xA8C6 then if c < 0xA82C then if c < 0xA827 then c >= 0xA825 else false else if c < 0xA8C4 then c < 0xA82D
    else true else if c < 0xA8FF then if c < 0xA8F2 then c >= 0xA8E0 else false else c < 0xA900 else if c < 0xA9B3 then if c < 0xA952 then if c < 0xA947 then
    c < 0xA92E else true else if c < 0xA983 then c >= 0xA980 else false else if c < 0xA9BA then if c < 0xA9B6 then c < 0xA9B4 else true else c >= 0xA9BC else
    if c < 0xAA4C then if c < 0xAA33 then if c < 0xAA29 then c == 0xA9E5 else if c < 0xAA31 then c < 0xAA2F else true else if c < 0xAA43 then if c < 0xAA37
    then c >= 0xAA35 else false else c < 0xAA44 else if c < 0xAAB2 then if c < 0xAA7D then if c < 0xAA7C then c < 0xAA4D else true else c == 0xAAB0 else if
    c < 0xAAB9 then if c < 0xAAB7 then c < 0xAAB5 else true else c >= 0xAABE
  }

  function IsMarkFromAAC0(c: uint32): bool
  {
    if c < 0x102E1 then if c < 0xABED then if c < 0xAAF7 then if c < 0xAAEC then c == 0xAAC1 else if c < 0xAAF6 then c < 0xAAEE else true else if c < 0xABE8
    then c == 0xABE5 else c < 0xABE9 else if c < 0xFE20 then if c < 0xFB1F then if c < 0xFB1E then c < 0xABEE else true else if c < 0xFE10 then c >= 0xFE00
    else false else if c < 0x101FE then if c < 0x101FD then c < 0xFE30 else true else c >= 0x102E0 else if c < 0x10A3F then if c < 0x10A07 then if
    c < 0x10A01 then if c < 0x1037B then c >= 0x10376 else false else c != 0x10A04 else if c < 0x10A38 then if c < 0x10A10 then c >= 0x10A0C else false else
    c < 0x10A3B else if c < 0x10D69 then if c < 0x10AE7 then if c < 0x10AE5 then c < 0x10A40 else true else if c < 0x10D28 then c >= 0x10D24 else false else
    if c < 0x10EAD then if c < 0x10EAB then c < 0x10D6E else true else c >= 0x10EFA
  }

  function IsMarkFrom10F00(c: uint32): bool
  {
    if c < 0x11103 then if c < 0x11073 then if c < 0x11002 then if c < 0x10F82 then if c < 0x10F51 then c >= 0x10F46 else false else if c < 0x11001 then
    c < 0x10F86 else true else if c < 0x11070 then if c < 0x11047 then c >= 0x11038 else false else c < 0x11071 else if c < 0x110B9 then if c < 0x11082 then
    if c < 0x1107F then c < 0x11075 else true else if c < 0x110B7 then c >= 0x110B3 else false else if c < 0x110C3 then if c < 0x110C2 then c < 0x110BB else
    true else c >= 0x11100 else if c < 0x111C9 then if c < 0x11174 then if c < 0x1112D then if c < 0x1112C then c >= 0x11127 else false else if c < 0x11173
    then c < 0x11135 else true else if c < 0x111B6 then if c < 0x11182 then c >= 0x11180 else false else c < 0x111BF else if c < 0x11234 then if c < 0x111D0
    then if c < 0x111CF then c < 0x111CD else true else if c < 0x11232 then c >= 0x1122F else false else if c < 0x11238 then c != 0x11235 else c >= 0x1123E
  }

  function IsMarkFrom1123F(c: uint32): bool
  {
    if c < 0x11438 then if c < 0x11341 then if c < 0x112EB then if c < 0x112DF then c == 0x11241 else if c < 0x112E3 then c < 0x112E0 else true else if
    c < 0x1133B then if c < 0x11302 then c >= 0x11300 else false else if c < 0x11340 then c < 0x1133D else true else if c < 0x113C1 then if c < 0x11370 then
    if c < 0x1136D then c >= 0x11366 else false else if c < 0x113BB then c < 0x11375 else true else if c < 0x113E1 then if c < 0x113D3 then if c < 0x113CE
    then false else c % 2 == 0 else false else c < 0x113E3 else if c < 0x114BB then if c < 0x1145E then if c < 0x11445 then if c < 0x11442 then c < 0x11440
    else true else c == 0x11446 else if c < 0x114B9 then if c < 0x114B3 then c < 0x1145F else true else c >= 0x114BA else if c < 0x115B6 then if c < 0x114C2
    then if c < 0x114C1 then c >= 0x114BF else false else if c < 0x115B2 then c < 0x114C4 else true else if c < 0x115BF then if c < 0x115BE then c >= 0x115BC
    else false else c < 0x115C1
  }

  function IsMarkFrom115DC(c: uint32): bool
  {
    if c < 0x11839 then if c < 0x116B6 then if c < 0x1163F then if c < 0x1163B then if c < 0x11633 then c < 0x115DE else true else c == 0x1163D else if
    c < 0x116AE then if c < 0x116AB then c < 0x11641 else c % 2 == 1 else c >= 0x116B0 else if c < 0x11726 then if c < 0x1171D then c == 0x116B7 else if
    c < 0x11722 then if c < 0x11720 then c % 2 == 1 else false else true else if c < 0x1182F then if c < 0x1172C then c >= 0x11727 else false else
    c < 0x11838 else if c < 0x119DC then if c < 0x11943 then if c < 0x1193D then if c < 0x1193B then c < 0x1183B else true else c == 0x1193E else if
    c < 0x119D8 then if c < 0x119D4 then c < 0x11944 else true else c >= 0x119DA else if c < 0x11A39 then if c < 0x11A01 then c == 0x119E0 else if
    c < 0x11A33 then c < 0x11A0B else true else if c < 0x11A47 then if c < 0x11A3F then c >= 0x11A3B else false else c < 0x11A48
  }

  function IsMarkFrom11A51(c: uint32): bool
  {
    if c < 0x11CB1 then if c < 0x11B66 then if c < 0x11A98 then if c < 0x11A5C then if c < 0x11A59 then c < 0x11A57 else true else if c < 0x11A97 then
    c >= 0x11A8A else false else if c < 0x11B61 then if c < 0x11B60 then c < 0x11A9A else true else if c < 0x11B65 then c >= 0x11B62 else false else if
    c < 0x11C3F then if c < 0x11C37 then if c < 0x11C30 then c < 0x11B67 else true else if c < 0x11C3E then c >= 0x11C38 else false else if c < 0x11CA8 then
    if c < 0x11C92 then c < 0x11C40 else true else c >= 0x11CAA else if c < 0x11D3F then if c < 0x11D37 then if c < 0x11CB5 then if c < 0x11CB4 then
    c >= 0x11CB2 else false else if c < 0x11D31 then c < 0x11CB7 else true else if c < 0x11D3C then c == 0x11D3A else c < 0x11D3E else if c < 0x11D95 then if
    c < 0x11D48 then c != 0x11D46 else if c < 0x11D92 then c >= 0x11D90 else false else if c < 0x11EF5 then if c < 0x11EF3 then if c < 0x11D98 then
    c % 2 == 1 else false else true else c >= 0x11F00
  }

  function IsMarkFrom11F02(c: uint32): bool
  {
    if c < 0x16F93 then if c < 0x1611E then if c < 0x11F5B then if c < 0x11F40 then if c < 0x11F3B then c >= 0x11F36 else false else if c < 0x11F5A then if
    c < 0x11F43 then c % 2 == 0 else false else true else if c < 0x13447 then c == 0x13440 else c < 0x13456 else if c < 0x16B30 then if c < 0x16130 then if
    c < 0x1612D then c < 0x1612A else true else if c < 0x16AF5 then c >= 0x16AF0 else false else if c < 0x16F50 then if c < 0x16F4F then c < 0x16B37 else
    true else c >= 0x16F8F else if c < 0x1D17B then if c < 0x1CF2E then if c < 0x1BC9D then c == 0x16FE4 else if c < 0x1CF00 then c < 0x1BC9F else true else
    if c < 0x1D167 then if c < 0x1CF47 then c >= 0x1CF30 else false else c < 0x1D16A else if c < 0x1D242 then if c < 0x1D18C then if c < 0x1D185 then
    c < 0x1D183 else true else if c < 0x1D1AE then c >= 0x1D1AA else false else if c < 0x1DA37 then if c < 0x1DA00 then c < 0x1D245 else true else
    c >= 0x1DA3B
  }

  function IsMarkFrom1DA6D(c: uint32): bool
  {
    if c < 0x1E2AE then if c < 0x1E019 then if c < 0x1DAA0 then if c < 0x1DA84 then c == 0x1DA75 else if c < 0x1DA9B then c < 0x1DA85 else true else if
    c < 0x1E000 then if c < 0x1DAB0 then c >= 0x1DAA1 else false else c != 0x1E007 else if c < 0x1E02B then if c < 0x1E023 then if c < 0x1E022 then
    c >= 0x1E01B else false else c != 0x1E025 else if c < 0x1E130 then c == 0x1E08F else c < 0x1E137 else if c < 0x1E6E7 then if c < 0x1E5EE then if
    c < 0x1E2F0 then if c < 0x1E2EC then c < 0x1E2AF else true else if c < 0x1E4F0 then c >= 0x1E4EC else false else if c < 0x1E6E4 then if c < 0x1E6E3 then
    c < 0x1E5F0 else true else c >= 0x1E6E6 else if c < 0x1E8D7 then if c < 0x1E6F5 then if c < 0x1E6F0 then c >= 0x1E6EE else false else if c < 0x1E8D0 then
    c < 0x1E6F6 else true else if c < 0xE0100 then if c < 0x1E94B then c >= 0x1E944 else false else c < 0xE01F0
  }

  // Category Mn.
  function IsMark(c: uint32): bool
  {
    if c < 0xA80C then if c < 0xE4F then if c < 0xA70 then if c < 0x829 then IsMarkFrom0000(c) else IsMarkFrom0829(c) else if c < 0xC3E then
    IsMarkFrom0A70(c) else IsMarkFrom0C3E(c) else if c < 0x1A60 then if c < 0x109E then IsMarkFrom0E4F(c) else IsMarkFrom109E(c) else if c < 0x1C36 then
    IsMarkFrom1A60(c) else IsMarkFrom1C36(c) else if c < 0x115DC then if c < 0x10F00 then if c < 0xAAC0 then IsMarkFromA80C(c) else IsMarkFromAAC0(c) else if
    c < 0x1123F then IsMarkFrom10F00(c) else IsMarkFrom1123F(c) else if c < 0x11F02 then if c < 0x11A51 then IsMarkFrom115DC(c) else IsMarkFrom11A51(c) else
    if c < 0x1DA6D then IsMarkFrom11F02(c) else IsMarkFrom1DA6D(c)
  }

  function IsPunctuationFrom0000(c: uint32): bool
  {
    if c < 0x5E then if c < 0x30 then if c < 0x25 then if c < 0x24 then c >= 0x21 else false else c != 0x2B else if c < 0x3F then if c < 0x3C then c >= 0x3A
    else false else if c < 0x5B then c < 0x41 else true else if c < 0xA2 then if c < 0x7B then c == 0x5F else if c < 0xA1 then if c < 0x7E then c % 2 == 1
    else false else true else if c < 0xAB then c == 0xA7 else if c < 0xB6 then c < 0xAC else true
  }

  function IsPunctuationFrom00B8(c: uint32): bool
  {
    if c < 0x5BE then if c < 0x387 then if c < 0xC0 then if c < 0xBC then c >= 0xBB else c >= 0xBF else c == 0x37E else if c < 0x560 then if c < 0x55A then
    c < 0x388 else true else if c < 0x58B then c >= 0x589 else false else if c < 0x5F3 then if c < 0x5C4 then if c < 0x5C3 then if c < 0x5C1 then c % 2 == 0
    else false else true else c == 0x5C6 else if c < 0x60B then if c < 0x609 then c < 0x5F5 else true else if c < 0x60E then c >= 0x60C else false
  }

  function IsPunctuationFrom061B(c: uint32): bool
  {
    if c < 0x830 then if c < 0x6D4 then if c < 0x620 then c != 0x61C else if c < 0x66E then c >= 0x66A else false else if c < 0x70E then if c < 0x700 then
    c < 0x6D5 else true else if c < 0x7FA then c >= 0x7F7 else false else if c < 0x970 then if c < 0x85F then if c < 0x85E then c < 0x83F else true else if
    c < 0x966 then c >= 0x964 else false else if c < 0x9FE then if c < 0x9FD then c < 0x971 else true else c == 0xA76
  }

  function IsPunctuationFrom0AF0(c: uint32): bool
  {
    if c < 0xF13 then if c < 0xDF5 then if c < 0xC84 then if c < 0xC77 then c < 0xAF1 else c < 0xC78 else if c < 0xDF4 then c < 0xC85 else true else if
    c < 0xE5A then c == 0xE4F else if c < 0xF04 then c < 0xE5C else true else if c < 0xF86 then if c < 0xF3A then c == 0xF14 else if c < 0xF85 then c < 0xF3E
    else true else if c < 0xFD9 then if c < 0xFD5 then c >= 0xFD0 else false else if c < 0x104A then c < 0xFDB else true
  }

  function IsPunctuationFrom1050(c: uint32): bool
  {
    if c < 0x16EE then if c < 0x1401 then if c < 0x1360 then c == 0x10FB else if c < 0x1400 then c < 0x1369 else true else if c < 0x169B then c == 0x166E
    else if c < 0x16EB then c < 0x169D else true else if c < 0x17DB then if c < 0x17D4 then if c < 0x1737 then c >= 0x1735 else false else c != 0x17D7 else
    if c < 0x1944 then if c < 0x180B then c >= 0x1800 else false else if c < 0x1A1E then c < 0x1946 else true
  }

  function IsPunctuationFrom1A20(c: uint32): bool
  {
    if c < 0x1C3B then if c < 0x1B5A then if c < 0x1AAE then if c < 0x1AA7 then c >= 0x1AA0 else c >= 0x1AA8 else if c < 0x1B50 then c >= 0x1B4E else false
    else if c < 0x1B80 then if c < 0x1B7D then c < 0x1B61 else true else if c < 0x1C00 then c >= 0x1BFC else false else if c < 0x1CD3 then if c < 0x1C80 then
    if c < 0x1C7E then c < 0x1C40 else true else if c < 0x1CC8 then c >= 0x1CC0 else false else if c < 0x2028 then if c < 0x2010 then c < 0x1CD4 else true
    else if c < 0x2044 then c >= 0x2030 else false
  }

  function IsPunctuationFrom2045(c: uint32): bool
  {
    if c < 0x2768 then if c < 0x208D then if c < 0x205F then c != 0x2052 else if c < 0x207F then c >= 0x207D else false else if c < 0x230C then if c < 0x2308
    then c < 0x208F else true else if c < 0x232B then c >= 0x2329 else false else if c < 0x2983 then if c < 0x27C7 then if c < 0x27C5 then c < 0x2776 else
    true else if c < 0x27F0 then c >= 0x27E6 else false else if c < 0x29DC then if c < 0x29D8 then c < 0x2999 else true else if c < 0x29FE then c >= 0x29FC
    else false
  }

  function IsPunctuationFrom2CF9(c: uint32): bool
  {
    if c < 0x3004 then if c < 0x2E2F then if c < 0x2D70 then if c < 0x2CFE then c < 0x2CFD else c < 0x2D00 else if c < 0x2E00 then c < 0x2D71 else true else
    if c < 0x2E52 then if c < 0x2E50 then c >= 0x2E30 else false else if c < 0x3001 then c < 0x2E5E else true else if c < 0x3031 then if c < 0x3014 then if
    c < 0x3012 then c >= 0x3008 else false else if c < 0x3030 then c < 0x3020 else true else if c < 0x30A0 then c == 0x303D else if c < 0x30FB then
    c < 0x30A1 else true
  }

  function IsPunctuationFrom30FC(c: uint32): bool
  {
    if c < 0xA878 then if c < 0xA674 then if c < 0xA60D then if c < 0xA500 then c >= 0xA4FE else false else if c < 0xA673 then c < 0xA610 else true else if
    c < 0xA6F2 then c == 0xA67E else if c < 0xA874 then c < 0xA6F8 else true else if c < 0xA8FD then if c < 0xA8F8 then if c < 0xA8D0 then c >= 0xA8CE else
    false else c != 0xA8FB else if c < 0xA95F then if c < 0xA930 then c >= 0xA92E else false else if c < 0xA9C1 then c < 0xA960 else true
  }

  function IsPunctuationFromA9CE(c: uint32): bool
  {
    if c < 0xFE10 then if c < 0xAAF0 then if c < 0xAA60 then if c < 0xA9E0 then c >= 0xA9DE else c >= 0xAA5C else if c < 0xAAE0 then c >= 0xAADE else false
    else if c < 0xABEC then if c < 0xABEB then c < 0xAAF2 else true else if c < 0xFD40 then c >= 0xFD3E else false else if c < 0xFE63 then if c < 0xFE53 then
    if c < 0xFE30 then c < 0xFE1A else true else if c < 0xFE62 then c >= 0xFE54 else false else if c < 0xFE69 then if c < 0xFE68 then c < 0xFE64 else true
    else if c < 0xFE6C then c >= 0xFE6A else false
  }

  function IsPunctuationFromFF01(c: uint32): bool
  {
    if c < 0xFF3F then if c < 0xFF1A then if c < 0xFF0B then c != 0xFF04 else if c < 0xFF10 then c >= 0xFF0C else false else if c < 0xFF21 then if c < 0xFF1F
    then c < 0xFF1C else true else if c < 0xFF3E then c >= 0xFF3B else false else if c < 0x10103 then if c < 0xFF60 then if c < 0xFF5B then c < 0xFF40 else
    c % 2 == 1 else if c < 0x10100 then c < 0xFF66 else true else if c < 0x103D0 then c == 0x1039F else if c < 0x1056F then c < 0x103D1 else true
  }

  function IsPunctuationFrom10570(c: uint32): bool
  {
    if c < 0x10B39 then if c < 0x10A50 then if c < 0x10920 then if c < 0x10858 then c >= 0x10857 else c >= 0x1091F else c == 0x1093F else if c < 0x10A80 then
    if c < 0x10A7F then c < 0x10A59 else true else if c < 0x10AF7 then c >= 0x10AF0 else false else if c < 0x10EAD then if c < 0x10B9D then if c < 0x10B99
    then c < 0x10B40 else true else c == 0x10D6E else if c < 0x10ED1 then if c < 0x10ED0 then c < 0x10EAE else true else if c < 0x10F5A then c >= 0x10F55
    else false
  }

  function IsPunctuationFrom10F86(c: uint32): bool
  {
    if c < 0x111C5 then if c < 0x110BE then if c < 0x1104E then if c < 0x11047 then c < 0x10F8A else true else if c < 0x110BD then c >= 0x110BB else false
    else if c < 0x11144 then if c < 0x11140 then c < 0x110C2 else true else if c < 0x11176 then c >= 0x11174 else false else if c < 0x111DD then if
    c < 0x111CE then if c < 0x111CD then c < 0x111C9 else true else c == 0x111DB else if c < 0x1123E then if c < 0x11238 then c < 0x111E0 else true else
    c == 0x112A9
  }

  function IsPunctuationFrom113D4(c: uint32): bool
  {
    if c < 0x115D8 then if c < 0x1145C then if c < 0x1144B then if c < 0x113D7 then c < 0x113D6 else c < 0x113D9 else if c < 0x1145A then c < 0x11450 else
    true else if c < 0x114C6 then c == 0x1145D else if c < 0x115C1 then c < 0x114C7 else true else if c < 0x116BA then if c < 0x11660 then if c < 0x11644
    then c >= 0x11641 else false else if c < 0x116B9 then c < 0x1166D else true else if c < 0x1183B then if c < 0x1173F then c >= 0x1173C else false else if
    c < 0x11944 then c < 0x1183C else true
  }

  function IsPunctuationFrom11947(c: uint32): bool
  {
    if c < 0x11BE2 then if c < 0x11A9D then if c < 0x11A3F then c == 0x119E2 else if c < 0x11A9A then c < 0x11A47 else true else if c < 0x11B00 then if
    c < 0x11AA3 then c >= 0x11A9E else false else if c < 0x11BE1 then c < 0x11B0A else true else if c < 0x11EF9 then if c < 0x11C70 then if c < 0x11C46 then
    c >= 0x11C41 else false else if c < 0x11EF7 then c < 0x11C72 else true else if c < 0x11FFF then if c < 0x11F50 then c >= 0x11F43 else false else if
    c < 0x12470 then c < 0x12000 else true
  }

  function IsPunctuationFrom12475(c: uint32): bool
  {
    if c < 0x16E97 then if c < 0x16B37 then if c < 0x16A70 then if c < 0x12FF3 then c >= 0x12FF1 else c >= 0x16A6E else c == 0x16AF5 else if c < 0x16B45 then
    if c < 0x16B44 then c < 0x16B3C else true else if c < 0x16D70 then c >= 0x16D6D else false else if c < 0x1DA87 then if c < 0x16FE3 then if c < 0x16FE2
    then c < 0x16E9B else true else c == 0x1BC9F else if c < 0x1E600 then if c < 0x1E5FF then c < 0x1DA8C else true else if c < 0x1E960 then c >= 0x1E95E
    else false
  }

  // Categories Pc, Pd, Ps, Pe, Pi, Pf, Po.
  function IsPunctuation(c: uint32): bool
  {
    if c < 0x30FC then if c < 0x1050 then if c < 0x61B then if c < 0xB8 then IsPunctuationFrom0000(c) else IsPunctuationFrom00B8(c) else if c < 0xAF0 then
    IsPunctuationFrom061B(c) else IsPunctuationFrom0AF0(c) else if c < 0x2045 then if c < 0x1A20 then IsPunctuationFrom1050(c) else IsPunctuationFrom1A20(c)
    else if c < 0x2CF9 then IsPunctuationFrom2045(c) else IsPunctuationFrom2CF9(c) else if c < 0x10F86 then if c < 0xFF01 then if c < 0xA9CE then
    IsPunctuationFrom30FC(c) else IsPunctuationFromA9CE(c) else if c < 0x10570 then IsPunctuationFromFF01(c) else IsPunctuationFrom10570(c) else if
    c < 0x11947 then if c < 0x113D4 then IsPunctuationFrom10F86(c) else IsPunctuationFrom113D4(c) else if c < 0x12475 then IsPunctuationFrom11947(c) else
    IsPunctuationFrom12475(c)
  }

  function IsLetterFrom0000(c: uint32): bool
  {
    if c < 0x2EC then if c < 0xC0 then if c < 0xAB then if c < 0x61 then if c < 0x5B then c >= 0x41 else false else if c < 0xAA then c < 0x7B else true else
    if c < 0xBA then c == 0xB5 else c < 0xBB else if c < 0x2C2 then if c < 0xF7 then c != 0xD7 else c >= 0xF8 else if c < 0x2E0 then if c < 0x2D2 then
    c >= 0x2C6 else false else c < 0x2E5 else if c < 0x386 then if c < 0x378 then if c < 0x375 then if c < 0x370 then if c < 0x2EF then c % 2 == 0 else false
    else true else c >= 0x376 else if c < 0x37F then if c < 0x37E then c >= 0x37A else false else c < 0x380 else if c < 0x38F then if c < 0x38B then
    c != 0x387 else if c < 0x38C then false else c % 2 == 0 else if c < 0x3F6 then c != 0x3A2 else c >= 0x3F7
  }

  function IsLetterFrom0482(c: uint32): bool
  {
    if c < 0x6E5 then if c < 0x5EF then if c < 0x55A then if c < 0x531 then if c < 0x530 then c >= 0x48A else false else if c < 0x559 then c < 0x557 else
    true else if c < 0x5D0 then if c < 0x589 then c >= 0x560 else false else c < 0x5EB else if c < 0x670 then if c < 0x64B then if c < 0x620 then c < 0x5F3
    else true else c >= 0x66E else if c < 0x6D5 then if c < 0x6D4 then c >= 0x671 else false else c < 0x6D6 else if c < 0x712 then if c < 0x6FD then if
    c < 0x6F0 then if c < 0x6EE then c < 0x6E7 else true else c >= 0x6FA else if c < 0x710 then c == 0x6FF else c < 0x711 else if c < 0x7B2 then if c < 0x7A6
    then if c < 0x74D then c < 0x730 else true else c >= 0x7B1 else if c < 0x7F4 then if c < 0x7EB then c >= 0x7CA else false else c < 0x7F6
  }

  function IsLetterFrom07FA(c: uint32): bool
  {
    if c < 0x93A then if c < 0x859 then if c < 0x824 then if c < 0x816 then if c < 0x800 then c < 0x7FB else true else c == 0x81A else if c < 0x829 then if
    c < 0x828 then c < 0x825 else true else c >= 0x840 else if c < 0x889 then if c < 0x870 then if c < 0x86B then c >= 0x860 else false else c < 0x888 else
    if c < 0x8CA then if c < 0x8A0 then c < 0x890 else true else c >= 0x904 else if c < 0x98D then if c < 0x958 then if c < 0x950 then c == 0x93D else
    c < 0x951 else if c < 0x981 then if c < 0x971 then c < 0x962 else true else c >= 0x985 else if c < 0x9AA then if c < 0x993 then if c < 0x991 then
    c >= 0x98F else false else c < 0x9A9 else if c < 0x9B3 then c != 0x9B1 else c >= 0x9B6
  }

  function IsLetterFrom09BA(c: uint32): bool
  {
    if c < 0xA32 then if c < 0x9FC then if c < 0x9DE then if c < 0x9CE then c == 0x9BD else if c < 0x9DC then c < 0x9CF else true else if c < 0x9F0 then if
    c < 0x9E2 then c >= 0x9DF else false else c < 0x9F2 else if c < 0xA11 then if c < 0xA0B then if c < 0xA05 then c < 0x9FD else true else c >= 0xA0F else
    if c < 0xA2A then if c < 0xA29 then c >= 0xA13 else false else c < 0xA31 else if c < 0xA72 then if c < 0xA3A then if c < 0xA37 then c != 0xA34 else
    c >= 0xA38 else if c < 0xA5E then if c < 0xA5D then c >= 0xA59 else false else c < 0xA5F else if c < 0xA92 then if c < 0xA8E then if c < 0xA85 then
    c < 0xA75 else true else c >= 0xA8F else if c < 0xAAA then if c < 0xAA9 then c >= 0xA93 else false else c < 0xAB1
  }

  function IsLetterFrom0AB2(c: uint32): bool
  {
    if c < 0xB34 then if c < 0xAFA then if c < 0xAD0 then if c < 0xABA then c != 0xAB4 else c == 0xABD else if c < 0xAE2 then if c < 0xAE0 then c < 0xAD1
    else true else c >= 0xAF9 else if c < 0xB13 then if c < 0xB0F then if c < 0xB0D then c >= 0xB05 else false else c < 0xB11 else if c < 0xB31 then
    c != 0xB29 else c >= 0xB32 else if c < 0xB72 then if c < 0xB5C then if c < 0xB3D then if c < 0xB3A then c >= 0xB35 else false else c < 0xB3E else if
    c < 0xB62 then c != 0xB5E else c >= 0xB71 else if c < 0xB8E then if c < 0xB85 then c == 0xB83 else c < 0xB8B else if c < 0xB96 then c != 0xB91 else
    c >= 0xB99
  }

  function IsLetterFrom0B9B(c: uint32): bool
  {
    if c < 0xC3E then if c < 0xBD1 then if c < 0xBA8 then if c < 0xBA0 then if c < 0xB9F then if c < 0xB9C then false else c % 2 == 0 else true else if
    c < 0xBA5 then c >= 0xBA3 else false else if c < 0xBBA then if c < 0xBAE then c < 0xBAB else true else c >= 0xBD0 else if c < 0xC12 then if c < 0xC0E
    then if c < 0xC0D then c >= 0xC05 else false else c < 0xC11 else if c < 0xC3A then c != 0xC29 else c >= 0xC3D else if c < 0xC8D then if c < 0xC60 then if
    c < 0xC5C then if c < 0xC5B then c >= 0xC58 else false else c < 0xC5E else if c < 0xC81 then if c < 0xC80 then c < 0xC62 else true else c >= 0xC85 else
    if c < 0xCAA then if c < 0xC92 then if c < 0xC91 then c >= 0xC8E else false else c < 0xCA9 else if c < 0xCBA then c != 0xCB4 else c >= 0xCBD
  }

  function IsLetterFrom0CBE(c: uint32): bool
  {
    if c < 0xD7A then if c < 0xD12 then if c < 0xCF3 then if c < 0xCE0 then if c < 0xCDF then c >= 0xCDC else false else if c < 0xCF1 then c < 0xCE2 else
    true else if c < 0xD0E then if c < 0xD0D then c >= 0xD04 else false else c < 0xD11 else if c < 0xD4F then if c < 0xD3E then if c < 0xD3D then c < 0xD3B
    else true else c >= 0xD4E else if c < 0xD5F then if c < 0xD57 then c >= 0xD54 else false else c < 0xD62 else if c < 0xDC0 then if c < 0xDB2 then if
    c < 0xD97 then if c < 0xD85 then c < 0xD80 else true else c >= 0xD9A else if c < 0xDBD then if c < 0xDBC then c >= 0xDB3 else false else c < 0xDBE else
    if c < 0xE34 then if c < 0xE31 then if c < 0xE01 then c < 0xDC7 else true else c >= 0xE32 else if c < 0xE81 then if c < 0xE47 then c >= 0xE40 else false
    else c < 0xE83
  }

  function IsLetterFrom0E84(c: uint32): bool
  {
    if c < 0xF48 then if c < 0xEBE then if c < 0xEA8 then if c < 0xE8C then if c < 0xE8B then if c < 0xE87 then c % 2 == 0 else true else false else if
    c < 0xEA5 then c < 0xEA4 else c % 2 == 1 else if c < 0xEB4 then c != 0xEB1 else c >= 0xEBD else if c < 0xEDC then if c < 0xEC6 then if c < 0xEC5 then
    c >= 0xEC0 else false else c < 0xEC7 else if c < 0xF01 then if c < 0xF00 then c < 0xEE0 else true else c >= 0xF40 else if c < 0x105A then if c < 0x102B
    then if c < 0xF88 then if c < 0xF6D then c >= 0xF49 else false else if c < 0x1000 then c < 0xF8D else true else if c < 0x1050 then c == 0x103F else
    c < 0x1056 else if c < 0x1067 then if c < 0x1062 then if c < 0x1061 then c < 0x105E else true else c >= 0x1065 else if c < 0x1075 then if c < 0x1071 then
    c >= 0x106E else false else c < 0x1082
  }

  function IsLetterFrom108E(c: uint32): bool
  {
    if c < 0x128A then if c < 0x1249 then if c < 0x10CD then if c < 0x10C6 then if c < 0x10A0 then c < 0x108F else true else c == 0x10C7 else if c < 0x10FB
    then if c < 0x10D0 then c < 0x10CE else true else c >= 0x10FC else if c < 0x1258 then if c < 0x1250 then if c < 0x124E then c >= 0x124A else false else
    c < 0x1257 else if c < 0x1260 then if c < 0x125E then if c < 0x125B then c % 2 == 0 else true else false else c < 0x1289 else if c < 0x12C6 then if
    c < 0x12B6 then if c < 0x12B1 then if c < 0x1290 then c < 0x128E else true else c >= 0x12B2 else if c < 0x12C0 then if c < 0x12BF then c >= 0x12B8 else
    false else if c < 0x12C3 then c % 2 == 0 else true else if c < 0x1312 then if c < 0x12D8 then if c < 0x12D7 then c >= 0x12C8 else false else c < 0x1311
    else if c < 0x135B then if c < 0x1318 then c < 0x1316 else true else c >= 0x1380
  }

  function IsLetterFrom1390(c: uint32): bool
  {
    if c < 0x1760 then if c < 0x16A0 then if c < 0x166D then if c < 0x13F8 then if c < 0x13F6 then c >= 0x13A0 else false else if c < 0x1401 then c < 0x13FE
    else true else if c < 0x1681 then if c < 0x1680 then c >= 0x166F else false else c < 0x169B else if c < 0x1712 then if c < 0x16F9 then if c < 0x16F1 then
    c < 0x16EB else true else c >= 0x1700 else if c < 0x1740 then if c < 0x1732 then c >= 0x171F else false else c < 0x1752 else if c < 0x1820 then if
    c < 0x17B4 then if c < 0x1771 then c != 0x176D else c >= 0x1780 else if c < 0x17DC then c == 0x17D7 else c < 0x17DD else if c < 0x18A9 then if c < 0x1885
    then if c < 0x1880 then c < 0x1879 else true else c >= 0x1887 else if c < 0x18B0 then c == 0x18AA else c < 0x18F6
  }

  function IsLetterFrom1900(c: uint32): bool
  {
    if c < 0x1BA1 then if c < 0x1A17 then if c < 0x1980 then if c < 0x196E then if c < 0x1950 then c < 0x191F else true else if c < 0x1975 then c >= 0x1970
    else false else if c < 0x19CA then if c < 0x19B0 then c < 0x19AC else true else c >= 0x1A00 else if c < 0x1B05 then if c < 0x1AA7 then if c < 0x1A55 then
    c >= 0x1A20 else false else c < 0x1AA8 else if c < 0x1B4D then if c < 0x1B45 then c < 0x1B34 else true else c >= 0x1B83 else if c < 0x1C7E then if
    c < 0x1C00 then if c < 0x1BBA then if c < 0x1BB0 then c >= 0x1BAE else false else c < 0x1BE6 else if c < 0x1C50 then if c < 0x1C4D then c < 0x1C24 else
    true else c >= 0x1C5A else if c < 0x1CBD then if c < 0x1C90 then if c < 0x1C8B then c >= 0x1C80 else false else c < 0x1CBB else if c < 0x1CED then if
    c < 0x1CE9 then c < 0x1CC0 else true else c >= 0x1CEE
  }

  function IsLetterFrom1CF4(c: uint32): bool
  {
    if c < 0x1FB5 then if c < 0x1F20 then if c < 0x1DC0 then if c < 0x1CFA then if c < 0x1CF7 then c >= 0x1CF5 else false else if c < 0x1D00 then c < 0x1CFB
    else true else if c < 0x1F18 then if c < 0x1F16 then c >= 0x1E00 else false else c < 0x1F1E else if c < 0x1F58 then if c < 0x1F4E then if c < 0x1F48 then
    c < 0x1F46 else true else c >= 0x1F50 else if c < 0x1F7E then if c < 0x1F60 then if c < 0x1F59 then false else c % 2 == 1 else true else c >= 0x1F80 else
    if c < 0x1FD6 then if c < 0x1FC5 then if c < 0x1FBE then if c < 0x1FBD then c >= 0x1FB6 else false else if c < 0x1FC2 then c < 0x1FBF else true else if
    c < 0x1FD0 then if c < 0x1FCD then c >= 0x1FC6 else false else c < 0x1FD4 else if c < 0x1FF5 then if c < 0x1FED then if c < 0x1FE0 then c < 0x1FDC else
    true else c >= 0x1FF2 else if c < 0x2071 then if c < 0x1FFD then c >= 0x1FF6 else false else c < 0x2072
  }

  function IsLetterFrom207F(c: uint32): bool
  {
    if c < 0x2145 then if c < 0x2116 then if c < 0x2107 then if c < 0x209D then if c < 0x2090 then c < 0x2080 else true else c == 0x2102 else if c < 0x2114
    then if c < 0x210A then c < 0x2108 else true else c >= 0x2115 else if c < 0x212E then if c < 0x2124 then if c < 0x211E then c >= 0x2119 else false else
    if c < 0x212B then c % 2 == 0 else true else if c < 0x213C then if c < 0x213A then c >= 0x212F else false else c < 0x2140 else if c < 0x2CF2 then if
    c < 0x2185 then if c < 0x214F then if c < 0x214E then c < 0x214A else true else c >= 0x2183 else if c < 0x2CEB then if c < 0x2CE5 then c >= 0x2C00 else
    false else c < 0x2CEF else if c < 0x2D28 then if c < 0x2D26 then if c < 0x2D00 then c < 0x2CF4 else true else c >= 0x2D27 else if c < 0x2D30 then
    c == 0x2D2D else c < 0x2D68
  }

  function IsLetterFrom2D6F(c: uint32): bool
  {
    if c < 0x2E30 then if c < 0x2DBF then if c < 0x2DA8 then if c < 0x2D97 then if c < 0x2D80 then c < 0x2D70 else true else if c < 0x2DA7 then c >= 0x2DA0
    else false else if c < 0x2DB7 then c != 0x2DAF else c >= 0x2DB8 else if c < 0x2DD0 then if c < 0x2DC8 then if c < 0x2DC7 then c >= 0x2DC0 else false else
    c < 0x2DCF else if c < 0x2DDF then c != 0x2DD7 else c >= 0x2E2F else if c < 0x30A0 then if c < 0x303B then if c < 0x3031 then if c < 0x3007 then
    c >= 0x3005 else false else c < 0x3036 else if c < 0x3097 then if c < 0x3041 then c < 0x303D else true else c >= 0x309D else if c < 0x3105 then if
    c < 0x30FC then if c < 0x30FB then c >= 0x30A1 else false else c < 0x3100 else if c < 0x318F then c != 0x3130 else c >= 0x31A0
  }

  function IsLetterFrom31C0(c: uint32): bool
  {
    if c < 0xA717 then if c < 0xA610 then if c < 0xA48D then if c < 0x3400 then if c < 0x3200 then c >= 0x31F0 else false else if c < 0x4E00 then c < 0x4DC0
    else true else if c < 0xA500 then if c < 0xA4FE then c >= 0xA4D0 else false else c < 0xA60D else if c < 0xA66F then if c < 0xA62C then if c < 0xA62A then
    c < 0xA620 else true else c >= 0xA640 else if c < 0xA6A0 then if c < 0xA69E then c >= 0xA67F else false else c < 0xA6E6 else if c < 0xA807 then if
    c < 0xA7DD then if c < 0xA789 then if c < 0xA722 then c < 0xA720 else true else c >= 0xA78B else if c < 0xA803 then if c < 0xA802 then c >= 0xA7F1 else
    false else c < 0xA806 else if c < 0xA874 then if c < 0xA823 then c != 0xA80B else c >= 0xA840 else if c < 0xA8F2 then if c < 0xA8B4 then c >= 0xA882 else
    false else c < 0xA8F8
  }

  function IsLetterFromA8FB(c: uint32): bool
  {
    if c < 0xAA29 then if c < 0xA9B3 then if c < 0xA930 then if c < 0xA8FF then c != 0xA8FC else if c < 0xA926 then c >= 0xA90A else false else if c < 0xA97D
    then if c < 0xA960 then c < 0xA947 else true else c >= 0xA984 else if c < 0xA9E6 then if c < 0xA9E0 then c == 0xA9CF else c < 0xA9E5 else if c < 0xA9FF
    then if c < 0xA9FA then c < 0xA9F0 else true else c >= 0xAA00 else if c < 0xAAB1 then if c < 0xAA77 then if c < 0xAA44 then if c < 0xAA43 then
    c >= 0xAA40 else false else if c < 0xAA60 then c < 0xAA4C else true else if c < 0xAA7E then c == 0xAA7A else c < 0xAAB0 else if c < 0xAABE then if
    c < 0xAAB7 then if c < 0xAAB5 then c < 0xAAB2 else true else c >= 0xAAB9 else if c < 0xAADB then if c < 0xAAC3 then if c < 0xAAC0 then false else
    c % 2 == 0 else false else c < 0xAADE
  }

  function IsLetterFromAAE0(c: uint32): bool
  {
    if c < 0xD7A4 then if c < 0xAB27 then if c < 0xAB09 then if c < 0xAAF5 then if c < 0xAAF2 then c < 0xAAEB else true else if c < 0xAB07 then c >= 0xAB01
    else false else if c < 0xAB17 then if c < 0xAB11 then c < 0xAB0F else true else c >= 0xAB20 else if c < 0xAB5C then if c < 0xAB30 then if c < 0xAB2F then
    c >= 0xAB28 else false else c < 0xAB5B else if c < 0xABE3 then if c < 0xAB70 then c < 0xAB6A else true else c >= 0xAC00 else if c < 0xFB07 then if
    c < 0xF900 then if c < 0xD7CB then if c < 0xD7C7 then c >= 0xD7B0 else false else c < 0xD7FC else if c < 0xFADA then if c < 0xFA70 then c < 0xFA6E else
    true else c >= 0xFB00 else if c < 0xFB1F then if c < 0xFB1D then if c < 0xFB18 then c >= 0xFB13 else false else c < 0xFB1E else if c < 0xFB37 then
    c != 0xFB29 else c >= 0xFB38
  }

  function IsLetterFromFB3D(c: uint32): bool
  {
    if c < 0xFF3B then if c < 0xFD90 then if c < 0xFB46 then if c < 0xFB42 then if c < 0xFB41 then if c < 0xFB3E then false else c % 2 == 0 else true else if
    c < 0xFB45 then c >= 0xFB43 else false else if c < 0xFD3E then if c < 0xFBD3 then c < 0xFBB2 else true else c >= 0xFD50 else if c < 0xFE70 then if
    c < 0xFDF0 then if c < 0xFDC8 then c >= 0xFD92 else false else c < 0xFDFC else if c < 0xFEFD then c != 0xFE75 else c >= 0xFF21 else if c < 0xFFD8 then if
    c < 0xFFC2 then if c < 0xFF66 then if c < 0xFF5B then c >= 0xFF41 else false else c < 0xFFBF else if c < 0xFFD0 then if c < 0xFFCA then c < 0xFFC8 else
    true else c >= 0xFFD2 else if c < 0x1000D then if c < 0x10000 then if c < 0xFFDD then c >= 0xFFDA else false else c < 0x1000C else if c < 0x1003B then
    c != 0x10027 else c >= 0x1003C
  }

  function IsLetterFrom1003E(c: uint32): bool
  {
    if c < 0x103A0 then if c < 0x10300 then if c < 0x100FB then if c < 0x10050 then if c < 0x1004E then c >= 0x1003F else false else if c < 0x10080 then
    c < 0x1005E else true else if c < 0x102A0 then if c < 0x1029D then c >= 0x10280 else false else c < 0x102D1 else if c < 0x1034A then if c < 0x10341 then
    if c < 0x1032D then c < 0x10320 else true else c >= 0x10342 else if c < 0x10380 then if c < 0x10376 then c >= 0x10350 else false else c < 0x1039E else if
    c < 0x10500 then if c < 0x1049E then if c < 0x103D0 then if c < 0x103C8 then c < 0x103C4 else true else c >= 0x10400 else if c < 0x104D8 then if
    c < 0x104D4 then c >= 0x104B0 else false else c < 0x104FC else if c < 0x1057B then if c < 0x10564 then if c < 0x10530 then c < 0x10528 else true else
    c >= 0x10570 else if c < 0x1058C then if c < 0x1058B then c >= 0x1057C else false else c < 0x10593
  }

  function IsLetterFrom10594(c: uint32): bool
  {
    if c < 0x107B1 then if c < 0x105F4 then if c < 0x105B3 then if c < 0x105A2 then c != 0x10596 else if c < 0x105B2 then c >= 0x105A3 else false else if
    c < 0x105BD then c != 0x105BA else c >= 0x105C0 else if c < 0x10760 then if c < 0x10740 then if c < 0x10737 then c >= 0x10600 else false else c < 0x10756
    else if c < 0x10786 then if c < 0x10780 then c < 0x10768 else true else c >= 0x10787 else if c < 0x1083C then if c < 0x10809 then if c < 0x10800 then if
    c < 0x107BB then c >= 0x107B2 else false else if c < 0x10808 then c < 0x10806 else true else if c < 0x10837 then if c < 0x10836 then c >= 0x1080A else
    false else c < 0x10839 else if c < 0x10877 then if c < 0x10856 then if c < 0x1083F then c < 0x1083D else true else c >= 0x10860 else if c < 0x108E0 then
    if c < 0x1089F then c >= 0x10880 else false else c < 0x108F3
  }

  function IsLetterFrom108F4(c: uint32): bool
  {
    if c < 0x10A7D then if c < 0x109C0 then if c < 0x10940 then if c < 0x10916 then if c < 0x10900 then c < 0x108F6 else true else if c < 0x1093A then
    c >= 0x10920 else false else if c < 0x109B8 then if c < 0x10980 then c < 0x1095A else true else c >= 0x109BE else if c < 0x10A15 then if c < 0x10A10 then
    c == 0x10A00 else c < 0x10A14 else if c < 0x10A36 then c != 0x10A18 else c >= 0x10A60 else if c < 0x10B56 then if c < 0x10AC9 then if c < 0x10AC0 then if
    c < 0x10A9D then c >= 0x10A80 else false else c < 0x10AC8 else if c < 0x10B36 then if c < 0x10B00 then c < 0x10AE5 else true else c >= 0x10B40 else if
    c < 0x10C00 then if c < 0x10B80 then if c < 0x10B73 then c >= 0x10B60 else false else c < 0x10B92 else if c < 0x10CB3 then if c < 0x10C80 then
    c < 0x10C49 else true else c >= 0x10CC0
  }

  function IsLetterFrom10CF3(c: uint32): bool
  {
    if c < 0x10FB0 then if c < 0x10EC2 then if c < 0x10D86 then if c < 0x10D4A then if c < 0x10D24 then c >= 0x10D00 else false else if c < 0x10D6F then
    c < 0x10D66 else true else if c < 0x10EB0 then if c < 0x10EAA then c >= 0x10E80 else false else c < 0x10EB2 else if c < 0x10F28 then if c < 0x10F1D then
    if c < 0x10F00 then c < 0x10EC8 else true else c >= 0x10F27 else if c < 0x10F70 then if c < 0x10F46 then c >= 0x10F30 else false else c < 0x10F82 else if
    c < 0x11083 then if c < 0x11038 then if c < 0x10FF7 then if c < 0x10FE0 then c < 0x10FC5 else true else c >= 0x11003 else if c < 0x11075 then if
    c < 0x11073 then c >= 0x11071 else false else c < 0x11076 else if c < 0x11127 then if c < 0x110E9 then if c < 0x110D0 then c < 0x110B0 else true else
    c >= 0x11103 else if c < 0x11147 then c == 0x11144 else c < 0x11148
  }

  function IsLetterFrom11150(c: uint32): bool
  {
    if c < 0x1128F then if c < 0x11212 then if c < 0x111C1 then if c < 0x11177 then if c < 0x11176 then c < 0x11173 else true else if c < 0x111B3 then
    c >= 0x11183 else false else if c < 0x111DD then if c < 0x111DA then c < 0x111C5 else c % 2 == 0 else c >= 0x11200 else if c < 0x11280 then if
    c < 0x1123F then if c < 0x1122C then c >= 0x11213 else false else c < 0x11241 else if c < 0x1128B then if c < 0x11288 then c < 0x11287 else c % 2 == 0
    else c < 0x1128E else if c < 0x11313 then if c < 0x112DF then if c < 0x112A9 then c != 0x1129E else c >= 0x112B0 else if c < 0x1130F then if c < 0x1130D
    then c >= 0x11305 else false else c < 0x11311 else if c < 0x11334 then if c < 0x11331 then c != 0x11329 else c >= 0x11332 else if c < 0x1133D then if
    c < 0x1133A then c >= 0x11335 else false else c < 0x1133E
  }

  function IsLetterFrom11350(c: uint32): bool
  {
    if c < 0x11462 then if c < 0x113B6 then if c < 0x1138B then if c < 0x11362 then if c < 0x1135D then c < 0x11351 else true else if c < 0x1138A then
    c >= 0x11380 else false else if c < 0x1138F then if c < 0x1138E then c < 0x1138C else true else c >= 0x11390 else if c < 0x11400 then if c < 0x113D1 then
    c == 0x113B7 else if c < 0x113D4 then c % 2 == 1 else false else if c < 0x1144B then if c < 0x11447 then c < 0x11435 else true else c >= 0x1145F else if
    c < 0x11600 then if c < 0x114C8 then if c < 0x114C4 then if c < 0x114B0 then c >= 0x11480 else false else c != 0x114C6 else if c < 0x115D8 then if
    c < 0x115AF then c >= 0x11580 else false else c < 0x115DC else if c < 0x116AB then if c < 0x11645 then if c < 0x11644 then c < 0x11630 else true else
    c >= 0x11680 else if c < 0x11700 then c == 0x116B8 else c < 0x1171B
  }

  function IsLetterFrom11740(c: uint32): bool
  {
    if c < 0x119D1 then if c < 0x11914 then if c < 0x118FF then if c < 0x1182C then if c < 0x11800 then c < 0x11747 else true else if c < 0x118E0 then
    c >= 0x118A0 else false else if c < 0x1190A then if c < 0x11909 then c < 0x11907 else true else c >= 0x1190C else if c < 0x1193F then if c < 0x11918 then
    if c < 0x11917 then c >= 0x11915 else false else c < 0x11930 else if c < 0x119A8 then if c < 0x119A0 then if c < 0x11942 then c % 2 == 1 else false else
    true else c >= 0x119AA else if c < 0x11A51 then if c < 0x11A0B then if c < 0x11A00 then if c < 0x119E4 then if c < 0x119E1 then false else c % 2 == 1
    else false else c < 0x11A01 else if c < 0x11A3B then if c < 0x11A3A then c < 0x11A33 else true else c >= 0x11A50 else if c < 0x11AB0 then if c < 0x11A9D
    then if c < 0x11A8A then c >= 0x11A5C else false else c < 0x11A9E else if c < 0x11BE1 then if c < 0x11BC0 then c < 0x11AF9 else true else c >= 0x11C00
  }

  function IsLetterFrom11C09(c: uint32): bool
  {
    if c < 0x11D98 then if c < 0x11D0B then if c < 0x11C90 then if c < 0x11C40 then if c < 0x11C2F then c >= 0x11C0A else false else if c < 0x11C72 then
    c < 0x11C41 else true else if c < 0x11D08 then if c < 0x11D07 then c >= 0x11D00 else false else c < 0x11D0A else if c < 0x11D66 then if c < 0x11D47 then
    if c < 0x11D46 then c < 0x11D31 else true else c >= 0x11D60 else if c < 0x11D6A then if c < 0x11D69 then c >= 0x11D67 else false else c < 0x11D8A else if
    c < 0x11F12 then if c < 0x11EF3 then if c < 0x11DDC then if c < 0x11DB0 then c < 0x11D99 else true else c >= 0x11EE0 else if c < 0x11F04 then
    c == 0x11F02 else c < 0x11F11 else if c < 0x1239A then if c < 0x11FB1 then if c < 0x11FB0 then c < 0x11F34 else true else c >= 0x12000 else if
    c < 0x12F90 then if c < 0x12544 then c >= 0x12480 else false else c < 0x12FF1
  }

  function IsLetterFrom13000(c: uint32): bool
  {
    if c < 0x16B44 then if c < 0x16A39 then if c < 0x14400 then if c < 0x13447 then if c < 0x13441 then c < 0x13430 else true else if c < 0x143FB then
    c >= 0x13460 else false else if c < 0x1611E then if c < 0x16100 then c < 0x14647 else true else c >= 0x16800 else if c < 0x16AD0 then if c < 0x16A70 then
    if c < 0x16A5F then c >= 0x16A40 else false else c < 0x16ABF else if c < 0x16B30 then if c < 0x16B00 then c < 0x16AEE else true else c >= 0x16B40 else if
    c < 0x16EB9 then if c < 0x16D40 then if c < 0x16B7D then if c < 0x16B78 then c >= 0x16B63 else false else c < 0x16B90 else if c < 0x16E80 then if
    c < 0x16E40 then c < 0x16D6D else true else c >= 0x16EA0 else if c < 0x16F50 then if c < 0x16F00 then if c < 0x16ED4 then c >= 0x16EBB else false else
    c < 0x16F4B else if c < 0x16FA0 then if c < 0x16F93 then c < 0x16F51 else true else c >= 0x16FE0
  }

  function IsLetterFrom16FE2(c: uint32): bool
  {
    if c < 0x1B150 then if c < 0x1AFF0 then if c < 0x18CD6 then if c < 0x16FF2 then c == 0x16FE3 else if c < 0x17000 then c < 0x16FF4 else true else if
    c < 0x18D80 then if c < 0x18D1F then c >= 0x18CFF else false else c < 0x18DF3 else if c < 0x1AFFF then if c < 0x1AFFC then c != 0x1AFF4 else c >= 0x1AFFD
    else if c < 0x1B132 then if c < 0x1B123 then c >= 0x1B000 else false else c < 0x1B133 else if c < 0x1BC7D then if c < 0x1B170 then if c < 0x1B156 then if
    c < 0x1B155 then c < 0x1B153 else true else if c < 0x1B168 then c >= 0x1B164 else false else if c < 0x1BC6B then if c < 0x1BC00 then c < 0x1B2FC else
    true else c >= 0x1BC70 else if c < 0x1D400 then if c < 0x1BC90 then if c < 0x1BC89 then c >= 0x1BC80 else false else c < 0x1BC9A else if c < 0x1D49D then
    c != 0x1D455 else c >= 0x1D49E
  }

  function IsLetterFrom1D4A0(c: uint32): bool
  {
    if c < 0x1D53A then if c < 0x1D4C4 then if c < 0x1D4AD then if c < 0x1D4A5 then c == 0x1D4A2 else if c < 0x1D4A9 then c < 0x1D4A7 else true else if
    c < 0x1D4BB then if c < 0x1D4BA then c >= 0x1D4AE else false else if c < 0x1D4BE then c % 2 == 1 else true else if c < 0x1D50D then if c < 0x1D507 then
    if c < 0x1D506 then c >= 0x1D4C5 else false else c < 0x1D50B else if c < 0x1D51D then c != 0x1D515 else c >= 0x1D51E else if c < 0x1D6A6 then if
    c < 0x1D546 then if c < 0x1D540 then if c < 0x1D53F then c >= 0x1D53B else false else c < 0x1D545 else if c < 0x1D551 then if c < 0x1D54A then
    c < 0x1D547 else true else c >= 0x1D552 else if c < 0x1D6DC then if c < 0x1D6C2 then if c < 0x1D6C1 then c >= 0x1D6A8 else false else c < 0x1D6DB else if
    c < 0x1D715 then c != 0x1D6FB else c >= 0x1D716
  }

  function IsLetterFrom1D735(c: uint32): bool
  {
    if c < 0x1E137 then if c < 0x1D7C4 then if c < 0x1D789 then if c < 0x1D750 then if c < 0x1D74F then c >= 0x1D736 else false else c != 0x1D76F else if
    c < 0x1D7AA then if c < 0x1D7A9 then c >= 0x1D78A else false else c < 0x1D7C3 else if c < 0x1DF2B then if c < 0x1DF1F then if c < 0x1DF00 then
    c < 0x1D7CC else true else c >= 0x1DF25 else if c < 0x1E100 then if c < 0x1E06E then c >= 0x1E030 else false else c < 0x1E12D else if c < 0x1E5D0 then if
    c < 0x1E2AE then if c < 0x1E14F then if c < 0x1E14E then c < 0x1E13E else true else c >= 0x1E290 else if c < 0x1E4D0 then if c < 0x1E2EC then
    c >= 0x1E2C0 else false else c < 0x1E4EC else if c < 0x1E6DF then if c < 0x1E5F1 then if c < 0x1E5F0 then c < 0x1E5EE else true else c >= 0x1E6C0 else if
    c < 0x1E6E4 then if c < 0x1E6E3 then c >= 0x1E6E0 else false else c < 0x1E6E6
  }

  function IsLetterFrom1E6E7(c: uint32): bool
  {
    if c < 0x1EE04 then if c < 0x1E7EF then if c < 0x1E7E0 then if c < 0x1E6F5 then if c < 0x1E6F0 then c < 0x1E6EE else true else if c < 0x1E700 then
    c >= 0x1E6FE else false else if c < 0x1E7EC then c != 0x1E7E7 else c >= 0x1E7ED else if c < 0x1E900 then if c < 0x1E800 then if c < 0x1E7FF then
    c >= 0x1E7F0 else false else c < 0x1E8C5 else if c < 0x1E94C then if c < 0x1E94B then c < 0x1E944 else true else c >= 0x1EE00 else if c < 0x1EE33 then if
    c < 0x1EE24 then if c < 0x1EE21 then if c < 0x1EE20 then c >= 0x1EE05 else false else c < 0x1EE23 else if c < 0x1EE28 then if c < 0x1EE27 then
    c < 0x1EE25 else true else c >= 0x1EE29 else if c < 0x1EE42 then if c < 0x1EE39 then if c < 0x1EE38 then c >= 0x1EE34 else false else if c < 0x1EE3C then
    c % 2 == 1 else false else if c < 0x1EE4E then if c < 0x1EE47 then c < 0x1EE43 else c % 2 == 1 else c < 0x1EE50
  }

  function IsLetterFrom1EE51(c: uint32): bool
  {
    if c < 0x1EEA4 then if c < 0x1EE74 then if c < 0x1EE65 then if c < 0x1EE55 then c != 0x1EE53 else if c < 0x1EE62 then if c < 0x1EE57 then false else
    c % 2 == 1 else c % 2 == 0 else if c < 0x1EE6C then if c < 0x1EE6B then c >= 0x1EE67 else false else c < 0x1EE73 else if c < 0x1EE81 then if c < 0x1EE7D
    then c != 0x1EE78 else if c < 0x1EE7E then false else c % 2 == 0 else if c < 0x1EE9C then c != 0x1EE8A else c >= 0x1EEA1 else if c < 0x2CEB0 then if
    c < 0x2A6E0 then if c < 0x1EEAB then if c < 0x1EEAA then c >= 0x1EEA5 else false else if c < 0x20000 then c < 0x1EEBC else true else if c < 0x2B820 then
    if c < 0x2B81E then c >= 0x2A700 else false else c < 0x2CEAE else if c < 0x2FA1E then if c < 0x2EE5E then if c < 0x2EBF0 then c < 0x2EBE1 else true else
    c >= 0x2F800 else if c < 0x31350 then if c < 0x3134B then c >= 0x30000 else false else c < 0x3347A
  }

  // Categories Lu, Ll, Lt, Lm, Lo.
  function IsLetter(c: uint32): bool
  {
    if c < 0xAAE0 then if c < 0x108E then if c < 0xAB2 then if c < 0x7FA then if c < 0x482 then IsLetterFrom0000(c) else IsLetterFrom0482(c) else if
    c < 0x9BA then IsLetterFrom07FA(c) else IsLetterFrom09BA(c) else if c < 0xCBE then if c < 0xB9B then IsLetterFrom0AB2(c) else IsLetterFrom0B9B(c) else if
    c < 0xE84 then IsLetterFrom0CBE(c) else IsLetterFrom0E84(c) else if c < 0x207F then if c < 0x1900 then if c < 0x1390 then IsLetterFrom108E(c) else
    IsLetterFrom1390(c) else if c < 0x1CF4 then IsLetterFrom1900(c) else IsLetterFrom1CF4(c) else if c < 0x31C0 then if c < 0x2D6F then IsLetterFrom207F(c)
    else IsLetterFrom2D6F(c) else if c < 0xA8FB then IsLetterFrom31C0(c) else IsLetterFromA8FB(c) else if c < 0x11740 then if c < 0x108F4 then if c < 0x1003E
    then if c < 0xFB3D then IsLetterFromAAE0(c) else IsLetterFromFB3D(c) else if c < 0x10594 then IsLetterFrom1003E(c) else IsLetterFrom10594(c) else if
    c < 0x11150 then if c < 0x10CF3 then IsLetterFrom108F4(c) else IsLetterFrom10CF3(c) else if c < 0x11350 then IsLetterFrom11150(c) else
    IsLetterFrom11350(c) else if c < 0x1D4A0 then if c < 0x13000 then if c < 0x11C09 then IsLetterFrom11740(c) else IsLetterFrom11C09(c) else if c < 0x16FE2
    then IsLetterFrom13000(c) else IsLetterFrom16FE2(c) else if c < 0x1E6E7 then if c < 0x1D735 then IsLetterFrom1D4A0(c) else IsLetterFrom1D735(c) else if
    c < 0x1EE51 then IsLetterFrom1E6E7(c) else IsLetterFrom1EE51(c)
  }

  function IsUpperFrom0000(c: uint32): bool
  {
    if c < 0x18C then if c < 0x148 then if c < 0xD8 then if c < 0xC0 then if c < 0x5B then c >= 0x41 else false else c < 0xD7 else if c < 0x137 then if
    c < 0x100 then c < 0xDF else c % 2 == 0 else if c < 0x139 then false else c % 2 == 1 else if c < 0x183 then if c < 0x17E then if c < 0x179 then if
    c < 0x14A then false else c % 2 == 0 else c % 2 == 1 else c >= 0x181 else if c < 0x188 then if c < 0x187 then if c < 0x184 then false else c % 2 == 0
    else true else c >= 0x189 else if c < 0x1A1 then if c < 0x196 then if c < 0x193 then if c < 0x192 then c >= 0x18E else false else c < 0x195 else if
    c < 0x19E then if c < 0x19C then c < 0x199 else true else c >= 0x19F else if c < 0x1AD then if c < 0x1AA then if c < 0x1A7 then if c < 0x1A2 then false
    else c % 2 == 0 else c % 2 == 1 else c >= 0x1AC else if c < 0x1B0 then c >= 0x1AE else c >= 0x1B1
  }

  function IsUpperFrom01B4(c: uint32): bool
  {
    if c < 0x1F6 then if c < 0x1CA then if c < 0x1BD then if c < 0x1B9 then if c < 0x1B8 then if c < 0x1B5 then false else c % 2 == 1 else true else
    c >= 0x1BC else if c < 0x1C7 then c == 0x1C4 else c < 0x1C8 else if c < 0x1EF then if c < 0x1DC then if c < 0x1CD then c < 0x1CB else c % 2 == 1 else if
    c < 0x1DE then false else c % 2 == 0 else if c < 0x1F4 then c == 0x1F1 else c < 0x1F5 else if c < 0x243 then if c < 0x23C then if c < 0x233 then if
    c < 0x1FA then c < 0x1F9 else c % 2 == 0 else c >= 0x23A else if c < 0x241 then if c < 0x23F then c >= 0x23D else false else c < 0x242 else if c < 0x373
    then if c < 0x24F then if c < 0x248 then c < 0x247 else c % 2 == 0 else if c < 0x370 then false else c % 2 == 0 else if c < 0x377 then c >= 0x376 else
    c >= 0x37F
  }

  function IsUpperFrom0380(c: uint32): bool
  {
    if c < 0x3F7 then if c < 0x3A3 then if c < 0x38C then if c < 0x388 then c == 0x386 else c < 0x38B else if c < 0x391 then if c < 0x390 then if c < 0x38F
    then c % 2 == 0 else true else false else c < 0x3A2 else if c < 0x3D5 then if c < 0x3D0 then if c < 0x3CF then c < 0x3AC else true else c >= 0x3D2 else
    if c < 0x3F4 then if c < 0x3EF then if c < 0x3D8 then false else c % 2 == 0 else false else c < 0x3F5 else if c < 0x4CE then if c < 0x430 then if
    c < 0x3FB then c != 0x3F8 else c >= 0x3FD else if c < 0x48A then if c < 0x481 then if c < 0x460 then false else c % 2 == 0 else false else if c < 0x4C1
    then c % 2 == 0 else c % 2 == 1 else if c < 0x10A0 then if c < 0x531 then if c < 0x52F then if c < 0x4D0 then false else c % 2 == 0 else false else
    c < 0x557 else if c < 0x10C7 then c < 0x10C6 else c < 0x10C8
  }

  function IsUpperFrom10CD(c: uint32): bool
  {
    if c < 0x1F38 then if c < 0x1E00 then if c < 0x1C8A then if c < 0x13F6 then if c < 0x13A0 then c < 0x10CE else true else c >= 0x1C89 else if c < 0x1CBD
    then if c < 0x1CBB then c >= 0x1C90 else false else c < 0x1CC0 else if c < 0x1F10 then if c < 0x1EFF then if c < 0x1E9E then if c < 0x1E95 then
    c % 2 == 0 else false else c % 2 == 0 else c >= 0x1F08 else if c < 0x1F28 then if c < 0x1F1E then c >= 0x1F18 else false else c < 0x1F30 else if
    c < 0x1FC8 then if c < 0x1F60 then if c < 0x1F4E then if c < 0x1F48 then c < 0x1F40 else true else if c < 0x1F59 then false else c % 2 == 1 else if
    c < 0x1FB8 then if c < 0x1F70 then c >= 0x1F68 else false else c < 0x1FBC else if c < 0x1FED then if c < 0x1FDC then if c < 0x1FD8 then c < 0x1FCC else
    true else c >= 0x1FE8 else if c < 0x2102 then if c < 0x1FFC then c >= 0x1FF8 else false else c < 0x2103
  }

  function IsUpperFrom2107(c: uint32): bool
  {
    if c < 0x2184 then if c < 0x2124 then if c < 0x2113 then if c < 0x210E then if c < 0x210B then c < 0x2108 else true else c >= 0x2110 else if c < 0x2119
    then c == 0x2115 else c < 0x211E else if c < 0x213E then if c < 0x2130 then if c < 0x212E then if c < 0x212B then c % 2 == 0 else true else false else
    c < 0x2134 else if c < 0x2146 then if c < 0x2145 then c < 0x2140 else true else c >= 0x2183 else if c < 0x2C72 then if c < 0x2C62 then if c < 0x2C60 then
    if c < 0x2C30 then c >= 0x2C00 else false else c < 0x2C61 else if c < 0x2C6E then if c < 0x2C67 then c < 0x2C65 else c % 2 == 1 else c < 0x2C71 else if
    c < 0x2C81 then if c < 0x2C76 then if c < 0x2C75 then c < 0x2C73 else true else c >= 0x2C7E else if c < 0x2CE3 then if c < 0x2C82 then false else
    c % 2 == 0 else if c < 0x2CEB then false else c % 2 == 1
  }

  function IsUpperFrom2CEE(c: uint32): bool
  {
    if c < 0xA7AF then if c < 0xA76F then if c < 0xA680 then if c < 0xA640 then c == 0x2CF2 else if c < 0xA66D then c % 2 == 0 else false else if c < 0xA72F
    then if c < 0xA722 then if c < 0xA69B then c % 2 == 0 else false else c % 2 == 0 else if c < 0xA732 then false else c % 2 == 0 else if c < 0xA78E then if
    c < 0xA787 then if c < 0xA77E then if c < 0xA779 then false else c % 2 == 1 else c % 2 == 0 else if c < 0xA78B then false else c % 2 == 1 else if
    c < 0xA796 then if c < 0xA793 then if c < 0xA790 then false else c % 2 == 0 else false else if c < 0xA7AB then c % 2 == 0 else true else if c < 0xA7F6
    then if c < 0xA7C8 then if c < 0xA7B6 then if c < 0xA7B5 then c >= 0xA7B0 else false else if c < 0xA7C5 then c % 2 == 0 else true else if c < 0xA7DD then
    if c < 0xA7CC then if c < 0xA7C9 then false else c % 2 == 1 else c % 2 == 0 else c >= 0xA7F5 else if c < 0x104B0 then if c < 0x10400 then if c < 0xFF3B
    then c >= 0xFF21 else false else c < 0x10428 else if c < 0x1057B then if c < 0x10570 then c < 0x104D4 else true else c >= 0x1057C
  }

  function IsUpperFrom1058B(c: uint32): bool
  {
    if c < 0x1D482 then if c < 0x118C0 then if c < 0x10C80 then if c < 0x10594 then if c < 0x10593 then c >= 0x1058C else false else c < 0x10596 else if
    c < 0x10D66 then if c < 0x10D50 then c < 0x10CB3 else true else c >= 0x118A0 else if c < 0x1D400 then if c < 0x16EA0 then if c < 0x16E60 then
    c >= 0x16E40 else false else c < 0x16EB9 else if c < 0x1D44E then if c < 0x1D434 then c < 0x1D41A else true else c >= 0x1D468 else if c < 0x1D4AD then if
    c < 0x1D4A2 then if c < 0x1D49E then c == 0x1D49C else c < 0x1D4A0 else if c < 0x1D4A7 then if c < 0x1D4A5 then c < 0x1D4A3 else true else c >= 0x1D4A9
    else if c < 0x1D504 then if c < 0x1D4D0 then if c < 0x1D4B6 then c >= 0x1D4AE else false else c < 0x1D4EA else if c < 0x1D507 then c < 0x1D506 else
    c < 0x1D50B
  }

  function IsUpperFrom1D50D(c: uint32): bool
  {
    if c < 0x1D608 then if c < 0x1D546 then if c < 0x1D53A then if c < 0x1D51D then c != 0x1D515 else c >= 0x1D538 else if c < 0x1D540 then if c < 0x1D53F
    then c >= 0x1D53B else false else c < 0x1D545 else if c < 0x1D586 then if c < 0x1D551 then if c < 0x1D54A then c < 0x1D547 else true else c >= 0x1D56C
    else if c < 0x1D5D4 then if c < 0x1D5BA then c >= 0x1D5A0 else false else c < 0x1D5EE else if c < 0x1D71C then if c < 0x1D68A then if c < 0x1D656 then if
    c < 0x1D63C then c < 0x1D622 else true else c >= 0x1D670 else if c < 0x1D6E2 then if c < 0x1D6C1 then c >= 0x1D6A8 else false else c < 0x1D6FB else if
    c < 0x1D7A9 then if c < 0x1D76F then if c < 0x1D756 then c < 0x1D735 else true else c >= 0x1D790 else if c < 0x1E900 then c == 0x1D7CA else c < 0x1E922
  }

  // Category Lu.
  function IsUpper(c: uint32): bool
  {
    if c < 0x2107 then if c < 0x380 then if c < 0x1B4 then IsUpperFrom0000(c) else IsUpperFrom01B4(c) else if c < 0x10CD then IsUpperFrom0380(c) else
    IsUpperFrom10CD(c) else if c < 0x1058B then if c < 0x2CEE then IsUpperFrom2107(c) else IsUpperFrom2CEE(c) else if c < 0x1D50D then IsUpperFrom1058B(c)
    else IsUpperFrom1D50D(c)
  }

  function IsLowerFrom0000(c: uint32): bool
  {
    if c < 0x192 then if c < 0x149 then if c < 0xF7 then if c < 0xB5 then if c < 0x7B then c >= 0x61 else false else if c < 0xDF then c < 0xB6 else true else
    if c < 0x101 then if c < 0x100 then c >= 0xF8 else false else if c < 0x138 then c % 2 == 1 else c % 2 == 0 else if c < 0x186 then if c < 0x17F then if
    c < 0x17A then if c < 0x178 then c % 2 == 1 else false else c % 2 == 0 else if c < 0x183 then c < 0x181 else c % 2 == 1 else if c < 0x18C then c == 0x188
    else c < 0x18E else if c < 0x1A9 then if c < 0x19E then if c < 0x196 then if c < 0x195 then c < 0x193 else true else if c < 0x19C then c >= 0x199 else
    false else if c < 0x1A6 then if c < 0x1A1 then c < 0x19F else c % 2 == 1 else c >= 0x1A8 else if c < 0x1B0 then if c < 0x1AD then if c < 0x1AC then
    c >= 0x1AA else false else c < 0x1AE else if c < 0x1B7 then if c < 0x1B4 then c < 0x1B1 else c % 2 == 0 else c >= 0x1B9
  }

  function IsLowerFrom01BB(c: uint32): bool
  {
    if c < 0x247 then if c < 0x1F3 then if c < 0x1CA then if c < 0x1C6 then if c < 0x1C0 then c >= 0x1BD else false else if c < 0x1C9 then c < 0x1C7 else
    true else if c < 0x1F0 then if c < 0x1DD then if c < 0x1CC then false else c % 2 == 0 else c % 2 == 1 else c < 0x1F1 else if c < 0x23D then if c < 0x234
    then if c < 0x1F9 then if c < 0x1F6 then c % 2 == 1 else false else c % 2 == 1 else if c < 0x23C then c < 0x23A else true else if c < 0x242 then if
    c < 0x241 then c >= 0x23F else false else c < 0x243 else if c < 0x390 then if c < 0x374 then if c < 0x296 then if c < 0x294 then if c < 0x250 then
    c % 2 == 1 else true else false else if c < 0x371 then c < 0x2B0 else c % 2 == 1 else if c < 0x37B then c == 0x377 else c < 0x37E else if c < 0x3D2 then
    if c < 0x3CF then if c < 0x3AC then c < 0x391 else true else c >= 0x3D0 else if c < 0x3D9 then if c < 0x3D8 then c >= 0x3D5 else false else if c < 0x3F0
    then c % 2 == 1 else true
  }

  function IsLowerFrom03F4(c: uint32): bool
  {
    if c < 0x13F8 then if c < 0x48B then if c < 0x3FD then if c < 0x3F8 then c == 0x3F5 else if c < 0x3FB then c < 0x3F9 else true else if c < 0x461 then if
    c < 0x460 then c >= 0x430 else false else if c < 0x482 then c % 2 == 1 else false else if c < 0x589 then if c < 0x4CF then if c < 0x4C2 then if c < 0x4C0
    then c % 2 == 1 else false else c % 2 == 0 else if c < 0x560 then if c < 0x530 then c % 2 == 1 else false else true else if c < 0x10FD then if c < 0x10FB
    then c >= 0x10D0 else false else c < 0x1100 else if c < 0x1D9B then if c < 0x1D00 then if c < 0x1C89 then if c < 0x1C80 then c < 0x13FE else true else
    c == 0x1C8A else if c < 0x1D78 then if c < 0x1D6B then c < 0x1D2C else true else c >= 0x1D79 else if c < 0x1F00 then if c < 0x1E9E then if c < 0x1E96
    then if c < 0x1E01 then false else c % 2 == 1 else true else if c < 0x1E9F then false else c % 2 == 1 else if c < 0x1F16 then if c < 0x1F10 then
    c < 0x1F08 else true else c >= 0x1F20
  }

  function IsLowerFrom1F28(c: uint32): bool
  {
    if c < 0x1FBF then if c < 0x1F80 then if c < 0x1F58 then if c < 0x1F40 then if c < 0x1F38 then c >= 0x1F30 else false else if c < 0x1F50 then c < 0x1F46
    else true else if c < 0x1F70 then if c < 0x1F68 then c >= 0x1F60 else false else c < 0x1F7E else if c < 0x1FB0 then if c < 0x1F98 then if c < 0x1F90 then
    c < 0x1F88 else true else if c < 0x1FA8 then c >= 0x1FA0 else false else if c < 0x1FB8 then c != 0x1FB5 else c >= 0x1FBE else if c < 0x1FF2 then if
    c < 0x1FD4 then if c < 0x1FC6 then if c < 0x1FC5 then c >= 0x1FC2 else false else if c < 0x1FD0 then c < 0x1FC8 else true else if c < 0x1FE0 then if
    c < 0x1FD8 then c >= 0x1FD6 else false else c < 0x1FE8 else if c < 0x210B then if c < 0x1FF8 then c != 0x1FF5 else c >= 0x210A else if c < 0x2113 then if
    c < 0x2110 then c >= 0x210E else false else c < 0x2114
  }

  function IsLowerFrom212F(c: uint32): bool
  {
    if c < 0x2C71 then if c < 0x214F then if c < 0x213C then if c < 0x2135 then if c < 0x2134 then c < 0x2130 else true else c == 0x2139 else if c < 0x214A
    then if c < 0x2146 then c < 0x213E else true else c >= 0x214E else if c < 0x2C62 then if c < 0x2C30 then c == 0x2184 else c != 0x2C60 else if c < 0x2C68
    then if c < 0x2C67 then c >= 0x2C65 else false else if c < 0x2C6D then c % 2 == 0 else false else if c < 0x2CF3 then if c < 0x2C81 then if c < 0x2C75
    then c != 0x2C72 else if c < 0x2C7C then c >= 0x2C76 else false else if c < 0x2CEC then if c < 0x2CE5 then if c < 0x2CE4 then c % 2 == 1 else true else
    false else if c < 0x2CEF then c % 2 == 0 else false else if c < 0x2D28 then if c < 0x2D26 then if c < 0x2D00 then c < 0x2CF4 else true else c >= 0x2D27
    else if c < 0xA641 then c == 0x2D2D else if c < 0xA66E then c % 2 == 1 else false
  }

  function IsLowerFromA681(c: uint32): bool
  {
    if c < 0xA7B5 then if c < 0xA788 then if c < 0xA772 then if c < 0xA730 then if c < 0xA723 then if c < 0xA69C then c % 2 == 1 else false else c % 2 == 1
    else if c < 0xA733 then c < 0xA732 else c % 2 == 1 else if c < 0xA77D then if c < 0xA77A then c < 0xA779 else c % 2 == 0 else if c < 0xA77F then false
    else c % 2 == 1 else if c < 0xA796 then if c < 0xA791 then if c < 0xA78F then if c < 0xA78C then false else c % 2 == 0 else false else c != 0xA792 else
    if c < 0xA7AF then if c < 0xA7AA then if c < 0xA797 then false else c % 2 == 1 else false else c < 0xA7B0 else if c < 0xAB5B then if c < 0xA7F6 then if
    c < 0xA7CB then if c < 0xA7C8 then if c < 0xA7C4 then c % 2 == 1 else false else c % 2 == 0 else if c < 0xA7DC then if c < 0xA7CD then false else
    c % 2 == 1 else false else if c < 0xA7FB then if c < 0xA7FA then c < 0xA7F7 else true else c >= 0xAB30 else if c < 0xFB00 then if c < 0xAB70 then if
    c < 0xAB69 then c >= 0xAB60 else false else c < 0xABC0 else if c < 0xFB18 then if c < 0xFB13 then c < 0xFB07 else true else c >= 0xFF41
  }

  function IsLowerFromFF5B(c: uint32): bool
  {
    if c < 0x16ED4 then if c < 0x105BB then if c < 0x105A2 then if c < 0x104D8 then if c < 0x10450 then c >= 0x10428 else false else if c < 0x10597 then
    c < 0x104FC else true else if c < 0x105B3 then if c < 0x105B2 then c >= 0x105A3 else false else c < 0x105BA else if c < 0x118C0 then if c < 0x10CF3 then
    if c < 0x10CC0 then c < 0x105BD else true else if c < 0x10D86 then c >= 0x10D70 else false else if c < 0x16E80 then if c < 0x16E60 then c < 0x118E0 else
    true else c >= 0x16EBB else if c < 0x1D4BB then if c < 0x1D468 then if c < 0x1D44E then if c < 0x1D434 then c >= 0x1D41A else false else c != 0x1D455
    else if c < 0x1D4B6 then if c < 0x1D49C then c >= 0x1D482 else false else c < 0x1D4BA else if c < 0x1D4EA then if c < 0x1D4C5 then if c < 0x1D4C4 then if
    c < 0x1D4BE then c % 2 == 1 else true else false else c < 0x1D4D0 else if c < 0x1D538 then if c < 0x1D51E then c < 0x1D504 else true else c >= 0x1D552
  }

  function IsLowerFrom1D56C(c: uint32): bool
  {
    if c < 0x1D74F then if c < 0x1D68A then if c < 0x1D608 then if c < 0x1D5BA then if c < 0x1D5A0 then c >= 0x1D586 else false else if c < 0x1D5EE then
    c < 0x1D5D4 else true else if c < 0x1D656 then if c < 0x1D63C then c >= 0x1D622 else false else c < 0x1D670 else if c < 0x1D6FC then if c < 0x1D6DB then
    if c < 0x1D6C2 then c < 0x1D6A6 else true else if c < 0x1D6E2 then c >= 0x1D6DC else false else if c < 0x1D71C then c != 0x1D715 else c >= 0x1D736 else
    if c < 0x1D7CB then if c < 0x1D790 then if c < 0x1D770 then if c < 0x1D756 then c >= 0x1D750 else false else c != 0x1D789 else if c < 0x1D7C4 then if
    c < 0x1D7C3 then c >= 0x1D7AA else false else c < 0x1D7CA else if c < 0x1DF1F then if c < 0x1DF0A then if c < 0x1DF00 then c < 0x1D7CC else true else
    c >= 0x1DF0B else if c < 0x1E922 then if c < 0x1DF2B then c >= 0x1DF25 else false else c < 0x1E944
  }

  // Category Ll.
  function IsLower(c: uint32): bool
  {
    if c < 0x212F then if c < 0x3F4 then if c < 0x1BB then IsLowerFrom0000(c) else IsLowerFrom01BB(c) else if c < 0x1F28 then IsLowerFrom03F4(c) else
    IsLowerFrom1F28(c) else if c < 0xFF5B then if c < 0xA681 then IsLowerFrom212F(c) else IsLowerFromA681(c) else if c < 0x1D56C then IsLowerFromFF5B(c) else
    IsLowerFrom1D56C(c)
  }

  function IsDigitFrom0000(c: uint32): bool
  {
    if c < 0xB70 then if c < 0x966 then if c < 0x6F0 then if c < 0x660 then if c < 0x3A then c >= 0x30 else false else c < 0x66A else if c < 0x7C0 then
    c < 0x6FA else c < 0x7CA else if c < 0xA70 then if c < 0x9F0 then if c < 0x9E6 then c < 0x970 else true else c >= 0xA66 else if c < 0xAF0 then c >= 0xAE6
    else c >= 0xB66 else if c < 0xDE6 then if c < 0xCE6 then if c < 0xC66 then if c < 0xBF0 then c >= 0xBE6 else false else c < 0xC70 else if c < 0xD66 then
    c < 0xCF0 else c < 0xD70 else if c < 0xEDA then if c < 0xE5A then if c < 0xE50 then c < 0xDF0 else true else c >= 0xED0 else if c < 0xF2A then c >= 0xF20
    else c >= 0x1040
  }

  function IsDigitFrom104A(c: uint32): bool
  {
    if c < 0x1BBA then if c < 0x19D0 then if c < 0x1810 then if c < 0x17E0 then if c < 0x109A then c >= 0x1090 else false else c < 0x17EA else if c < 0x1946
    then c < 0x181A else c < 0x1950 else if c < 0x1A9A then if c < 0x1A8A then if c < 0x1A80 then c < 0x19DA else true else c >= 0x1A90 else if c < 0x1B5A
    then c >= 0x1B50 else c >= 0x1BB0 else if c < 0xA900 then if c < 0xA620 then if c < 0x1C50 then if c < 0x1C4A then c >= 0x1C40 else false else c < 0x1C5A
    else if c < 0xA8D0 then c < 0xA62A else c < 0xA8DA else if c < 0xA9FA then if c < 0xA9DA then if c < 0xA9D0 then c < 0xA90A else true else c >= 0xA9F0
    else if c < 0xAA5A then c >= 0xAA50 else c >= 0xABF0
  }

  function IsDigitFromABFA(c: uint32): bool
  {
    if c < 0x112FA then if c < 0x11066 then if c < 0x10D30 then if c < 0x104A0 then if c < 0xFF1A then c >= 0xFF10 else false else c < 0x104AA else if
    c < 0x10D40 then c < 0x10D3A else c < 0x10D4A else if c < 0x11140 then if c < 0x110FA then if c < 0x110F0 then c < 0x11070 else true else c >= 0x11136
    else if c < 0x111DA then c >= 0x111D0 else c >= 0x112F0 else if c < 0x116D0 then if c < 0x11650 then if c < 0x114D0 then if c < 0x1145A then c >= 0x11450
    else false else c < 0x114DA else if c < 0x116C0 then c < 0x1165A else c < 0x116CA else if c < 0x118EA then if c < 0x1173A then if c < 0x11730 then
    c < 0x116E4 else true else c >= 0x118E0 else if c < 0x1195A then c >= 0x11950 else c >= 0x11BF0
  }

  function IsDigitFrom11BFA(c: uint32): bool
  {
    if c < 0x16D70 then if c < 0x11F5A then if c < 0x11DA0 then if c < 0x11D50 then if c < 0x11C5A then c >= 0x11C50 else false else c < 0x11D5A else if
    c < 0x11DEA then if c < 0x11DE0 then c < 0x11DAA else true else c >= 0x11F50 else if c < 0x16AC0 then if c < 0x16A60 then if c < 0x1613A then
    c >= 0x16130 else false else c < 0x16A6A else if c < 0x16B50 then c < 0x16ACA else c < 0x16B5A else if c < 0x1E2FA then if c < 0x1D800 then if
    c < 0x1CCFA then if c < 0x1CCF0 then c < 0x16D7A else true else c >= 0x1D7CE else if c < 0x1E14A then c >= 0x1E140 else c >= 0x1E2F0 else if c < 0x1E950
    then if c < 0x1E5F1 then if c < 0x1E4FA then c >= 0x1E4F0 else false else c < 0x1E5FB else if c < 0x1FBF0 then c < 0x1E95A else c < 0x1FBFA
  }

  // Category Nd.
  function IsDigit(c: uint32): bool
  {
    if c < 0xABFA then if c < 0x104A then IsDigitFrom0000(c) else IsDigitFrom104A(c) else if c < 0x11BFA then IsDigitFromABFA(c) else IsDigitFrom11BFA(c)
  }

  // The property White_Space.
  function IsSpace(c: uint32): bool
  {
    if c < 0x2000 then if c < 0x86 then if c < 0x20 then if c < 0xE then c >= 9 else false else if c < 0x85 then c < 0x21 else true else if c < 0x1680 then
    c == 0xA0 else c < 0x1681 else if c < 0x2030 then if c < 0x202A then if c < 0x2028 then c < 0x200B else true else c >= 0x202F else if c < 0x3000 then
    c == 0x205F else c < 0x3001
  }

  function LowerFrom0000(c: uint32): (r: uint32)
    requires 0 <= c < 0x19E
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x187 then if c < 0x131 then if c < 0xD8 then if c < 0xC0 then if c < 0x5B then if c < 0x41 then c else c + 0x20 else c else if c < 0xD7 then
    c + 0x20 else c else if c < 0x100 then if c < 0xDF then c + 0x20 else c else if c < 0x130 then (if c % 2 == 0 then c + 1 else c) else c - 0xC7 else if
    c < 0x17F then if c < 0x178 then if c < 0x149 then if c < 0x138 then (if c % 2 == 0 then c + 1 else c) else (if c % 2 == 1 then c + 1 else c) else (if
    c % 2 == 0 then c + 1 else c) else if c < 0x179 then c - 0x79 else (if c % 2 == 1 then c + 1 else c) else if c < 0x182 then if c < 0x181 then c else
    c + 0xD2 else if c < 0x186 then (if c % 2 == 0 then c + 1 else c) else c + 0xCE else if c < 0x194 then if c < 0x18F then if c < 0x18D then if c < 0x18B
    then if c < 0x189 then (if c % 2 == 1 then c + 1 else c) else c + 0xCD else (if c % 2 == 1 then c + 1 else c) else if c < 0x18E then c else c + 0x4F else
    if c < 0x191 then if c < 0x190 then c + 0xCA else c + 0xCB else if c < 0x193 then (if c % 2 == 1 then c + 1 else c) else c + 0xCD else if c < 0x198 then
    if c < 0x196 then if c < 0x195 then c + 0xCF else c else if c < 0x197 then c + 0xD3 else c + 0xD1 else if c < 0x19C then if c < 0x19A then (if c % 2 == 0
    then c + 1 else c) else c else if c < 0x19D then c + 0xD3 else c + 0xD5
  }

  function LowerFrom019E(c: uint32): (r: uint32)
    requires 0x19E <= c < 0x23E
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1C5 then if c < 0x1AF then if c < 0x1A9 then if c < 0x1A6 then if c < 0x1A0 then if c < 0x19F then c else c + 0xD6 else (if c % 2 == 0 then
    c + 1 else c) else if c < 0x1A7 then c + 0xDA else (if c % 2 == 1 then c + 1 else c) else if c < 0x1AC then if c < 0x1AA then c + 0xDA else c else if
    c < 0x1AE then (if c % 2 == 0 then c + 1 else c) else c + 0xDA else if c < 0x1BA then if c < 0x1B7 then if c < 0x1B3 then if c < 0x1B1 then (if
    c % 2 == 1 then c + 1 else c) else c + 0xD9 else (if c % 2 == 1 then c + 1 else c) else if c < 0x1B8 then c + 0xDB else (if c % 2 == 0 then c + 1 else c)
    else if c < 0x1BE then if c < 0x1BC then c else (if c % 2 == 0 then c + 1 else c) else if c < 0x1C4 then c else c + 2 else if c < 0x1F6 then if c < 0x1DD
    then if c < 0x1CA then if c < 0x1C8 then if c < 0x1C7 then (if c % 2 == 1 then c + 1 else c) else c + 2 else (if c % 2 == 0 then c + 1 else c) else if
    c < 0x1CB then c + 2 else (if c % 2 == 1 then c + 1 else c) else if c < 0x1F1 then if c < 0x1F0 then (if c % 2 == 0 then c + 1 else c) else c else if
    c < 0x1F2 then c + 2 else (if c % 2 == 0 then c + 1 else c) else if c < 0x234 then if c < 0x220 then if c < 0x1F8 then if c < 0x1F7 then c - 0x61 else
    c - 0x38 else (if c % 2 == 0 then c + 1 else c) else if c < 0x221 then c - 0x82 else (if c % 2 == 0 then c + 1 else c) else if c < 0x23B then if
    c < 0x23A then c else c + 0x2A2B else if c < 0x23D then (if c % 2 == 1 then c + 1 else c) else c - 0xA3
  }

  function LowerFrom023E(c: uint32): (r: uint32)
    requires 0x23E <= c < 0x3FC
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x38C then if c < 0x374 then if c < 0x245 then if c < 0x243 then if c < 0x241 then if c < 0x23F then c + 0x2A28 else c else (if c % 2 == 1 then
    c + 1 else c) else if c < 0x244 then c - 0xC3 else c + 0x45 else if c < 0x250 then if c < 0x246 then c + 0x47 else (if c % 2 == 0 then c + 1 else c) else
    if c < 0x370 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0x386 then if c < 0x37F then if c < 0x378 then if c < 0x376 then c else (if
    c % 2 == 0 then c + 1 else c) else c else if c < 0x380 then c + 0x74 else c else if c < 0x388 then if c < 0x387 then c + 0x26 else c else if c < 0x38B
    then c + 0x25 else c else if c < 0x3D0 then if c < 0x3A2 then if c < 0x390 then if c < 0x38E then if c < 0x38D then c + 0x40 else c else c + 0x3F else if
    c < 0x391 then c else c + 0x20 else if c < 0x3AC then if c < 0x3A3 then c else c + 0x20 else if c < 0x3CF then c else c + 8 else if c < 0x3F5 then if
    c < 0x3F0 then if c < 0x3D8 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0x3F4 then c else c - 0x3C else if c < 0x3F9 then if c < 0x3F7 then
    c else (if c % 2 == 1 then c + 1 else c) else if c < 0x3FA then c - 7 else (if c % 2 == 0 then c + 1 else c)
  }

  function LowerFrom03FC(c: uint32): (r: uint32)
    requires 0x3FC <= c < 0x1F18
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x10CD then if c < 0x4C1 then if c < 0x460 then if c < 0x410 then if c < 0x400 then if c < 0x3FD then c else c - 0x82 else c + 0x50 else if
    c < 0x430 then c + 0x20 else c else if c < 0x48A then if c < 0x482 then (if c % 2 == 0 then c + 1 else c) else c else if c < 0x4C0 then (if c % 2 == 0
    then c + 1 else c) else c + 0xF else if c < 0x10A0 then if c < 0x531 then if c < 0x530 then if c < 0x4CF then (if c % 2 == 1 then c + 1 else c) else (if
    c % 2 == 0 then c + 1 else c) else c else if c < 0x557 then c + 0x30 else c else if c < 0x10C7 then if c < 0x10C6 then c + 0x1C60 else c else if
    c < 0x10C8 then c + 0x1C60 else c else if c < 0x1CBD then if c < 0x1C89 then if c < 0x13F0 then if c < 0x13A0 then if c < 0x10CE then c + 0x1C60 else c
    else c + 0x97D0 else if c < 0x13F6 then c + 8 else c else if c < 0x1C90 then if c < 0x1C8B then (if c % 2 == 1 then c + 1 else c) else c else if
    c < 0x1CBB then c - 0xBC0 else c else if c < 0x1E9F then if c < 0x1E96 then if c < 0x1E00 then if c < 0x1CC0 then c - 0xBC0 else c else (if c % 2 == 0
    then c + 1 else c) else if c < 0x1E9E then c else c - 0x1DBF else if c < 0x1F08 then if c < 0x1F00 then (if c % 2 == 0 then c + 1 else c) else c else if
    c < 0x1F10 then c - 8 else c
  }

  function LowerFrom1F18(c: uint32): (r: uint32)
    requires 0x1F18 <= c < 0x1FEA
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1F88 then if c < 0x1F5A then if c < 0x1F40 then if c < 0x1F30 then if c < 0x1F28 then if c < 0x1F1E then c - 8 else c else c - 8 else if
    c < 0x1F38 then c else c - 8 else if c < 0x1F4E then if c < 0x1F48 then c else c - 8 else if c < 0x1F59 then c else c - 8 else if c < 0x1F5F then if
    c < 0x1F5D then if c == 0x1F5B then c - 8 else c else if c < 0x1F5E then c - 8 else c else if c < 0x1F68 then if c < 0x1F60 then c - 8 else c else if
    c < 0x1F70 then c - 8 else c else if c < 0x1FBD then if c < 0x1FB0 then if c < 0x1FA0 then if c < 0x1F98 then if c < 0x1F90 then c - 8 else c else c - 8
    else if c < 0x1FA8 then c else c - 8 else if c < 0x1FBA then if c < 0x1FB8 then c else c - 8 else if c < 0x1FBC then c - 0x4A else c - 9 else if
    c < 0x1FD8 then if c < 0x1FCC then if c < 0x1FC8 then c else c - 0x56 else if c < 0x1FCD then c - 9 else c else if c < 0x1FDC then if c < 0x1FDA then
    c - 8 else c - 0x64 else if c < 0x1FE8 then c else c - 8
  }

  function LowerFrom1FEA(c: uint32): (r: uint32)
    requires 0x1FEA <= c < 0x2C80
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x24B6 then if c < 0x212A then if c < 0x1FFC then if c < 0x1FF8 then if c < 0x1FED then if c < 0x1FEC then c - 0x70 else c - 7 else c else if
    c < 0x1FFA then c - 0x80 else c - 0x7E else if c < 0x2126 then if c < 0x1FFD then c - 9 else c else if c < 0x2127 then c - 0x1D5D else c else if
    c < 0x2160 then if c < 0x2132 then if c < 0x212C then if c < 0x212B then c - 0x20BF else c - 0x2046 else c else if c < 0x2133 then c + 0x1C else c else
    if c < 0x2183 then if c < 0x2170 then c + 0x10 else c else if c < 0x2185 then (if c % 2 == 1 then c + 1 else c) else c else if c < 0x2C67 then if
    c < 0x2C62 then if c < 0x2C30 then if c < 0x2C00 then if c < 0x24D0 then c + 0x1A else c else c + 0x30 else if c < 0x2C60 then c else (if c % 2 == 0 then
    c + 1 else c) else if c < 0x2C64 then if c < 0x2C63 then c - 0x29F7 else c - 0xEE6 else if c < 0x2C65 then c - 0x29E7 else c else if c < 0x2C71 then if
    c < 0x2C6F then if c < 0x2C6E then if c < 0x2C6D then (if c % 2 == 1 then c + 1 else c) else c - 0x2A1C else c - 0x29FD else if c < 0x2C70 then
    c - 0x2A1F else c - 0x2A1E else if c < 0x2C77 then if c < 0x2C74 then (if c % 2 == 0 then c + 1 else c) else (if c % 2 == 1 then c + 1 else c) else if
    c < 0x2C7E then c else c - 0x2A3F
  }

  function LowerFrom2C80(c: uint32): (r: uint32)
    requires 0x2C80 <= c < 0xA7C4
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0xA78B then if c < 0xA69C then if c < 0x2CF4 then if c < 0x2CEF then if c < 0x2CEB then if c < 0x2CE4 then (if c % 2 == 0 then c + 1 else c) else
    c else (if c % 2 == 1 then c + 1 else c) else if c < 0x2CF2 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA66E then if c < 0xA640 then c
    else (if c % 2 == 0 then c + 1 else c) else if c < 0xA680 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA779 then if c < 0xA732 then if
    c < 0xA730 then if c < 0xA722 then c else (if c % 2 == 0 then c + 1 else c) else c else if c < 0xA770 then (if c % 2 == 0 then c + 1 else c) else c else
    if c < 0xA77E then if c < 0xA77D then (if c % 2 == 1 then c + 1 else c) else c - 0x8A04 else if c < 0xA788 then (if c % 2 == 0 then c + 1 else c) else c
    else if c < 0xA7AD then if c < 0xA796 then if c < 0xA790 then if c < 0xA78E then if c < 0xA78D then (if c % 2 == 1 then c + 1 else c) else c - 0xA528
    else c else if c < 0xA794 then (if c % 2 == 0 then c + 1 else c) else c else if c < 0xA7AB then if c < 0xA7AA then (if c % 2 == 0 then c + 1 else c) else
    c - 0xA544 else if c < 0xA7AC then c - 0xA54F else c - 0xA54B else if c < 0xA7B1 then if c < 0xA7AF then if c < 0xA7AE then c - 0xA541 else c - 0xA544
    else if c < 0xA7B0 then c else c - 0xA512 else if c < 0xA7B3 then if c < 0xA7B2 then c - 0xA52A else c - 0xA515 else if c < 0xA7B4 then c + 0x3A0 else
    (if c % 2 == 0 then c + 1 else c)
  }

  function LowerFromA7C4(c: uint32): (r: uint32)
    requires 0xA7C4 <= c < 0x110000 && !(0xD800 <= c < 0xE000)
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1057C then if c < 0xA7F7 then if c < 0xA7CC then if c < 0xA7C7 then if c < 0xA7C6 then if c < 0xA7C5 then c - 0x30 else c - 0xA543 else
    c - 0x8A38 else if c < 0xA7CB then (if c % 2 == 1 then c + 1 else c) else c - 0xA567 else if c < 0xA7DD then if c < 0xA7DC then (if c % 2 == 0 then c + 1
    else c) else c - 0xA641 else if c < 0xA7F5 then c else (if c % 2 == 1 then c + 1 else c) else if c < 0x104B0 then if c < 0x10400 then if c < 0xFF3B then
    if c < 0xFF21 then c else c + 0x20 else c else if c < 0x10428 then c + 0x28 else c else if c < 0x10570 then if c < 0x104D4 then c + 0x28 else c else if
    c < 0x1057B then c + 0x27 else c else if c < 0x10D66 then if c < 0x10596 then if c < 0x10593 then if c == 0x1058B then c else c + 0x27 else if
    c < 0x10594 then c else c + 0x27 else if c < 0x10CB3 then if c < 0x10C80 then c else c + 0x40 else if c < 0x10D50 then c else c + 0x20 else if
    c < 0x16EA0 then if c < 0x16E40 then if c < 0x118C0 then if c < 0x118A0 then c else c + 0x20 else c else if c < 0x16E60 then c + 0x20 else c else if
    c < 0x1E900 then if c < 0x16EB9 then c + 0x1B else c else if c < 0x1E922 then c + 0x22 else c
  }

  // The character in small letters (Simple_Lowercase_Mapping).
  function Lower(c: uint32): (r: uint32)
    requires c < 0xD800 || 0xE000 <= c < 0x110000
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1F18 then if c < 0x23E then if c < 0x19E then LowerFrom0000(c) else LowerFrom019E(c) else if c < 0x3FC then LowerFrom023E(c) else
    LowerFrom03FC(c) else if c < 0x2C80 then if c < 0x1FEA then LowerFrom1F18(c) else LowerFrom1FEA(c) else if c < 0xA7C4 then LowerFrom2C80(c) else
    LowerFromA7C4(c)
  }

  function FoldSimpleFrom0000(c: uint32): (r: uint32)
    requires 0 <= c < 0x19F
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x186 then if c < 0x130 then if c < 0xC0 then if c < 0xB5 then if c < 0x5B then if c < 0x41 then c else c + 0x20 else c else if c < 0xB6 then
    c + 0x307 else c else if c < 0xDF then if c == 0xD7 then c else c + 0x20 else if c < 0x100 then c else (if c % 2 == 0 then c + 1 else c) else if
    c < 0x179 then if c < 0x149 then if c < 0x138 then if c < 0x132 then c else (if c % 2 == 0 then c + 1 else c) else (if c % 2 == 1 then c + 1 else c) else
    if c < 0x178 then (if c % 2 == 0 then c + 1 else c) else c - 0x79 else if c < 0x181 then if c < 0x180 then if c < 0x17F then (if c % 2 == 1 then c + 1
    else c) else c - 0x10C else c else if c < 0x182 then c + 0xD2 else (if c % 2 == 0 then c + 1 else c) else if c < 0x194 then if c < 0x18E then if
    c < 0x18B then if c < 0x189 then if c < 0x187 then c + 0xCE else (if c % 2 == 1 then c + 1 else c) else c + 0xCD else if c < 0x18D then (if c % 2 == 1
    then c + 1 else c) else c else if c < 0x191 then if c < 0x190 then if c < 0x18F then c + 0x4F else c + 0xCA else c + 0xCB else if c < 0x193 then (if
    c % 2 == 1 then c + 1 else c) else c + 0xCD else if c < 0x19A then if c < 0x197 then if c < 0x196 then if c < 0x195 then c + 0xCF else c else c + 0xD3
    else if c < 0x198 then c + 0xD1 else (if c % 2 == 0 then c + 1 else c) else if c < 0x19D then if c < 0x19C then c else c + 0xD3 else if c < 0x19E then
    c + 0xD5 else c
  }

  function FoldSimpleFrom019F(c: uint32): (r: uint32)
    requires 0x19F <= c < 0x245
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1CA then if c < 0x1B3 then if c < 0x1AA then if c < 0x1A7 then if c < 0x1A6 then if c < 0x1A0 then c + 0xD6 else (if c % 2 == 0 then c + 1 else
    c) else c + 0xDA else if c < 0x1A9 then (if c % 2 == 1 then c + 1 else c) else c + 0xDA else if c < 0x1AF then if c < 0x1AE then if c < 0x1AC then c else
    (if c % 2 == 0 then c + 1 else c) else c + 0xDA else if c < 0x1B1 then (if c % 2 == 1 then c + 1 else c) else c + 0xD9 else if c < 0x1BE then if
    c < 0x1BA then if c < 0x1B8 then if c < 0x1B7 then (if c % 2 == 1 then c + 1 else c) else c + 0xDB else (if c % 2 == 0 then c + 1 else c) else if
    c < 0x1BC then c else (if c % 2 == 0 then c + 1 else c) else if c < 0x1C7 then if c < 0x1C5 then if c < 0x1C4 then c else c + 2 else (if c % 2 == 1 then
    c + 1 else c) else if c < 0x1C8 then c + 2 else (if c % 2 == 0 then c + 1 else c) else if c < 0x221 then if c < 0x1F2 then if c < 0x1F0 then if c < 0x1DD
    then if c < 0x1CB then c + 2 else (if c % 2 == 1 then c + 1 else c) else (if c % 2 == 0 then c + 1 else c) else if c < 0x1F1 then c else c + 2 else if
    c < 0x1F8 then if c < 0x1F7 then if c < 0x1F6 then (if c % 2 == 0 then c + 1 else c) else c - 0x61 else c - 0x38 else if c < 0x220 then (if c % 2 == 0
    then c + 1 else c) else c - 0x82 else if c < 0x23E then if c < 0x23B then if c < 0x23A then if c < 0x234 then (if c % 2 == 0 then c + 1 else c) else c
    else c + 0x2A2B else if c < 0x23D then (if c % 2 == 1 then c + 1 else c) else c - 0xA3 else if c < 0x243 then if c < 0x241 then if c < 0x23F then
    c + 0x2A28 else c else (if c % 2 == 1 then c + 1 else c) else if c < 0x244 then c - 0xC3 else c + 0x45
  }

  function FoldSimpleFrom0245(c: uint32): (r: uint32)
    requires 0x245 <= c < 0x3FA
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x3A2 then if c < 0x380 then if c < 0x370 then if c < 0x345 then if c < 0x250 then if c < 0x246 then c + 0x47 else (if c % 2 == 0 then c + 1 else
    c) else c else if c < 0x346 then c + 0x74 else c else if c < 0x378 then if c < 0x376 then if c < 0x374 then (if c % 2 == 0 then c + 1 else c) else c else
    (if c % 2 == 0 then c + 1 else c) else if c < 0x37F then c else c + 0x74 else if c < 0x38C then if c < 0x388 then if c == 0x386 then c + 0x26 else c else
    if c < 0x38B then c + 0x25 else c else if c < 0x390 then if c < 0x38E then if c < 0x38D then c + 0x40 else c else c + 0x3F else if c < 0x391 then c else
    c + 0x20 else if c < 0x3D6 then if c < 0x3CF then if c < 0x3C2 then if c < 0x3AC then if c < 0x3A3 then c else c + 0x20 else c else if c < 0x3C4 then (if
    c % 2 == 0 then c + 1 else c) else c else if c < 0x3D2 then if c < 0x3D1 then if c < 0x3D0 then c + 8 else c - 0x1E else c - 0x19 else if c < 0x3D5 then
    c else c - 0xF else if c < 0x3F4 then if c < 0x3F1 then if c < 0x3F0 then if c < 0x3D7 then c - 0x16 else (if c % 2 == 0 then c + 1 else c) else c - 0x36
    else if c < 0x3F2 then c - 0x30 else c else if c < 0x3F6 then if c < 0x3F5 then c - 0x3C else c - 0x40 else if c < 0x3F9 then (if c % 2 == 1 then c + 1
    else c) else c - 7
  }

  function FoldSimpleFrom03FA(c: uint32): (r: uint32)
    requires 0x3FA <= c < 0x1E9C
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x10CE then if c < 0x4C1 then if c < 0x430 then if c < 0x400 then if c < 0x3FD then if c < 0x3FC then (if c % 2 == 0 then c + 1 else c) else c
    else c - 0x82 else if c < 0x410 then c + 0x50 else c + 0x20 else if c < 0x48A then if c < 0x482 then if c < 0x460 then c else (if c % 2 == 0 then c + 1
    else c) else c else if c < 0x4C0 then (if c % 2 == 0 then c + 1 else c) else c + 0xF else if c < 0x10A0 then if c < 0x531 then if c < 0x530 then if
    c < 0x4CF then (if c % 2 == 1 then c + 1 else c) else (if c % 2 == 0 then c + 1 else c) else c else if c < 0x557 then c + 0x30 else c else if c < 0x10C8
    then if c == 0x10C6 then c else c + 0x1C60 else if c < 0x10CD then c else c + 0x1C60 else if c < 0x1C88 then if c < 0x1C82 then if c < 0x1C80 then if
    c < 0x13FE then if c < 0x13F8 then c else c - 8 else c else if c < 0x1C81 then c - 0x184E else c - 0x184D else if c < 0x1C86 then if c < 0x1C85 then if
    c < 0x1C83 then c - 0x1844 else c - 0x1842 else c - 0x1843 else if c < 0x1C87 then c - 0x183C else c - 0x1824 else if c < 0x1CBD then if c < 0x1C90 then
    if c < 0x1C8B then if c < 0x1C89 then c + 0x89C3 else (if c % 2 == 1 then c + 1 else c) else c else if c < 0x1CBB then c - 0xBC0 else c else if
    c < 0x1E96 then if c < 0x1E00 then if c < 0x1CC0 then c - 0xBC0 else c else (if c % 2 == 0 then c + 1 else c) else if c < 0x1E9B then c else c - 0x3A
  }

  function FoldSimpleFrom1E9C(c: uint32): (r: uint32)
    requires 0x1E9C <= c < 0x1FD3
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1F5F then if c < 0x1F38 then if c < 0x1F10 then if c < 0x1F00 then if c < 0x1E9F then if c < 0x1E9E then c else c - 0x1DBF else (if c % 2 == 0
    then c + 1 else c) else if c < 0x1F08 then c else c - 8 else if c < 0x1F28 then if c < 0x1F1E then if c < 0x1F18 then c else c - 8 else c else if
    c < 0x1F30 then c - 8 else c else if c < 0x1F5A then if c < 0x1F4E then if c < 0x1F48 then if c < 0x1F40 then c - 8 else c else c - 8 else if c < 0x1F59
    then c else c - 8 else if c < 0x1F5D then if c == 0x1F5B then c - 8 else c else if c < 0x1F5E then c - 8 else c else if c < 0x1FB8 then if c < 0x1F90
    then if c < 0x1F70 then if c < 0x1F68 then if c < 0x1F60 then c - 8 else c else c - 8 else if c < 0x1F88 then c else c - 8 else if c < 0x1FA8 then if
    c < 0x1FA0 then if c < 0x1F98 then c else c - 8 else c else if c < 0x1FB0 then c - 8 else c else if c < 0x1FBF then if c < 0x1FBD then if c < 0x1FBC then
    if c < 0x1FBA then c - 8 else c - 0x4A else c - 9 else if c < 0x1FBE then c else c - 0x1C05 else if c < 0x1FCC then if c < 0x1FC8 then c else c - 0x56
    else if c < 0x1FCD then c - 9 else c
  }

  function FoldSimpleFrom1FD3(c: uint32): (r: uint32)
    requires 0x1FD3 <= c < 0x2C71
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x2132 then if c < 0x1FED then if c < 0x1FE3 then if c < 0x1FDA then if c < 0x1FD8 then if c < 0x1FD4 then c - 0x1C43 else c else c - 8 else if
    c < 0x1FDC then c - 0x64 else c else if c < 0x1FEA then if c < 0x1FE8 then if c < 0x1FE4 then c - 0x1C33 else c else c - 8 else if c < 0x1FEC then
    c - 0x70 else c - 7 else if c < 0x2126 then if c < 0x1FFC then if c < 0x1FFA then if c < 0x1FF8 then c else c - 0x80 else c - 0x7E else if c < 0x1FFD
    then c - 9 else c else if c < 0x212B then if c < 0x212A then if c < 0x2127 then c - 0x1D5D else c else c - 0x20BF else if c < 0x212C then c - 0x2046 else
    c else if c < 0x2C60 then if c < 0x2185 then if c < 0x2170 then if c < 0x2160 then if c < 0x2133 then c + 0x1C else c else c + 0x10 else if c < 0x2183
    then c else (if c % 2 == 1 then c + 1 else c) else if c < 0x2C00 then if c < 0x24D0 then if c < 0x24B6 then c else c + 0x1A else c else if c < 0x2C30
    then c + 0x30 else c else if c < 0x2C67 then if c < 0x2C64 then if c < 0x2C63 then if c < 0x2C62 then (if c % 2 == 0 then c + 1 else c) else c - 0x29F7
    else c - 0xEE6 else if c < 0x2C65 then c - 0x29E7 else c else if c < 0x2C6F then if c < 0x2C6E then if c < 0x2C6D then (if c % 2 == 1 then c + 1 else c)
    else c - 0x2A1C else c - 0x29FD else if c < 0x2C70 then c - 0x2A1F else c - 0x2A1E
  }

  function FoldSimpleFrom2C71(c: uint32): (r: uint32)
    requires 0x2C71 <= c < 0xA7C4
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0xA77E then if c < 0xA640 then if c < 0x2CE4 then if c < 0x2C7E then if c < 0x2C77 then if c < 0x2C74 then (if c % 2 == 0 then c + 1 else c) else
    (if c % 2 == 1 then c + 1 else c) else c else if c < 0x2C80 then c - 0x2A3F else (if c % 2 == 0 then c + 1 else c) else if c < 0x2CF2 then if c < 0x2CEF
    then if c < 0x2CEB then c else (if c % 2 == 1 then c + 1 else c) else c else if c < 0x2CF4 then (if c % 2 == 0 then c + 1 else c) else c else if
    c < 0xA730 then if c < 0xA69C then if c < 0xA680 then if c < 0xA66E then (if c % 2 == 0 then c + 1 else c) else c else (if c % 2 == 0 then c + 1 else c)
    else if c < 0xA722 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA779 then if c < 0xA770 then if c < 0xA732 then c else (if c % 2 == 0 then
    c + 1 else c) else c else if c < 0xA77D then (if c % 2 == 1 then c + 1 else c) else c - 0x8A04 else if c < 0xA7AC then if c < 0xA790 then if c < 0xA78D
    then if c < 0xA78B then if c < 0xA788 then (if c % 2 == 0 then c + 1 else c) else c else (if c % 2 == 1 then c + 1 else c) else if c < 0xA78E then
    c - 0xA528 else c else if c < 0xA7AA then if c < 0xA796 then if c < 0xA794 then (if c % 2 == 0 then c + 1 else c) else c else (if c % 2 == 0 then c + 1
    else c) else if c < 0xA7AB then c - 0xA544 else c - 0xA54F else if c < 0xA7B1 then if c < 0xA7AF then if c < 0xA7AE then if c < 0xA7AD then c - 0xA54B
    else c - 0xA541 else c - 0xA544 else if c < 0xA7B0 then c else c - 0xA512 else if c < 0xA7B3 then if c < 0xA7B2 then c - 0xA52A else c - 0xA515 else if
    c < 0xA7B4 then c + 0x3A0 else (if c % 2 == 0 then c + 1 else c)
  }

  function FoldSimpleFromA7C4(c: uint32): (r: uint32)
    requires 0xA7C4 <= c < 0x110000 && !(0xD800 <= c < 0xE000)
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x10570 then if c < 0xAB70 then if c < 0xA7CC then if c < 0xA7C7 then if c < 0xA7C6 then if c < 0xA7C5 then c - 0x30 else c - 0xA543 else
    c - 0x8A38 else if c < 0xA7CB then (if c % 2 == 1 then c + 1 else c) else c - 0xA567 else if c < 0xA7F5 then if c < 0xA7DD then if c < 0xA7DC then (if
    c % 2 == 0 then c + 1 else c) else c - 0xA641 else c else if c < 0xA7F7 then (if c % 2 == 1 then c + 1 else c) else c else if c < 0xFF3B then if
    c < 0xFB07 then if c < 0xFB05 then if c < 0xABC0 then c - 0x97D0 else c else (if c % 2 == 1 then c + 1 else c) else if c < 0xFF21 then c else c + 0x20
    else if c < 0x104B0 then if c < 0x10428 then if c < 0x10400 then c else c + 0x28 else c else if c < 0x104D4 then c + 0x28 else c else if c < 0x10D50 then
    if c < 0x10593 then if c < 0x1058B then if c == 0x1057B then c else c + 0x27 else if c < 0x1058C then c else c + 0x27 else if c < 0x10C80 then if
    c < 0x10596 then if c < 0x10594 then c else c + 0x27 else c else if c < 0x10CB3 then c + 0x40 else c else if c < 0x16E60 then if c < 0x118C0 then if
    c < 0x118A0 then if c < 0x10D66 then c + 0x20 else c else c + 0x20 else if c < 0x16E40 then c else c + 0x20 else if c < 0x1E900 then if c < 0x16EB9 then
    if c < 0x16EA0 then c else c + 0x1B else c else if c < 0x1E922 then c + 0x22 else c
  }

  // Without the difference of capital and small letters, as one character (CaseFolding.txt, C and S).
  function FoldSimple(c: uint32): (r: uint32)
    requires c < 0xD800 || 0xE000 <= c < 0x110000
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1E9C then if c < 0x245 then if c < 0x19F then FoldSimpleFrom0000(c) else FoldSimpleFrom019F(c) else if c < 0x3FA then FoldSimpleFrom0245(c) else
    FoldSimpleFrom03FA(c) else if c < 0x2C71 then if c < 0x1FD3 then FoldSimpleFrom1E9C(c) else FoldSimpleFrom1FD3(c) else if c < 0xA7C4 then
    FoldSimpleFrom2C71(c) else FoldSimpleFromA7C4(c)
  }

  function FoldFullFrom0000(c: uint32): (r: uint32)
    requires 0 <= c < 0x1A0
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x182 then if c < 0x130 then if c < 0xD7 then if c < 0xB5 then if c < 0x5B then if c < 0x41 then c else c + 0x20 else c else if c < 0xC0 then if
    c < 0xB6 then c + 0x307 else c else c + 0x20 else if c < 0xE0 then if c < 0xDF then if c < 0xD8 then c else c + 0x20 else 0 else if c < 0x100 then c else
    (if c % 2 == 0 then c + 1 else c) else if c < 0x178 then if c < 0x149 then if c < 0x138 then if c < 0x131 then 0 else (if c % 2 == 0 then c + 1 else c)
    else (if c % 2 == 1 then c + 1 else c) else if c < 0x14A then 0 else (if c % 2 == 0 then c + 1 else c) else if c < 0x180 then if c < 0x17F then if
    c < 0x179 then c - 0x79 else (if c % 2 == 1 then c + 1 else c) else c - 0x10C else if c < 0x181 then c else c + 0xD2 else if c < 0x194 then if c < 0x18E
    then if c < 0x189 then if c < 0x187 then if c < 0x186 then (if c % 2 == 0 then c + 1 else c) else c + 0xCE else (if c % 2 == 1 then c + 1 else c) else if
    c < 0x18D then if c < 0x18B then c + 0xCD else (if c % 2 == 1 then c + 1 else c) else c else if c < 0x191 then if c < 0x190 then if c < 0x18F then
    c + 0x4F else c + 0xCA else c + 0xCB else if c < 0x193 then (if c % 2 == 1 then c + 1 else c) else c + 0xCD else if c < 0x19A then if c < 0x197 then if
    c < 0x196 then if c < 0x195 then c + 0xCF else c else c + 0xD3 else if c < 0x198 then c + 0xD1 else (if c % 2 == 0 then c + 1 else c) else if c < 0x19E
    then if c < 0x19D then if c < 0x19C then c else c + 0xD3 else c + 0xD5 else if c < 0x19F then c else c + 0xD6
  }

  function FoldFullFrom01A0(c: uint32): (r: uint32)
    requires 0x1A0 <= c < 0x345
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1DD then if c < 0x1B8 then if c < 0x1AE then if c < 0x1A9 then if c < 0x1A7 then if c < 0x1A6 then (if c % 2 == 0 then c + 1 else c) else
    c + 0xDA else (if c % 2 == 1 then c + 1 else c) else if c < 0x1AC then if c < 0x1AA then c + 0xDA else c else (if c % 2 == 0 then c + 1 else c) else if
    c < 0x1B3 then if c < 0x1B1 then if c < 0x1AF then c + 0xDA else (if c % 2 == 1 then c + 1 else c) else c + 0xD9 else if c < 0x1B7 then (if c % 2 == 1
    then c + 1 else c) else c + 0xDB else if c < 0x1C5 then if c < 0x1BE then if c < 0x1BC then if c < 0x1BA then (if c % 2 == 0 then c + 1 else c) else c
    else (if c % 2 == 0 then c + 1 else c) else if c < 0x1C4 then c else c + 2 else if c < 0x1CA then if c < 0x1C8 then if c < 0x1C7 then (if c % 2 == 1 then
    c + 1 else c) else c + 2 else (if c % 2 == 0 then c + 1 else c) else if c < 0x1CB then c + 2 else (if c % 2 == 1 then c + 1 else c) else if c < 0x23B
    then if c < 0x1F8 then if c < 0x1F2 then if c < 0x1F1 then if c < 0x1F0 then (if c % 2 == 0 then c + 1 else c) else 0 else c + 2 else if c < 0x1F7 then
    if c < 0x1F6 then (if c % 2 == 0 then c + 1 else c) else c - 0x61 else c - 0x38 else if c < 0x234 then if c == 0x220 then c - 0x82 else if c % 2 == 0
    then c + 1 else c else if c < 0x23A then c else c + 0x2A2B else if c < 0x243 then if c < 0x23F then if c < 0x23E then if c < 0x23D then (if c % 2 == 1
    then c + 1 else c) else c - 0xA3 else c + 0x2A28 else if c < 0x241 then c else (if c % 2 == 1 then c + 1 else c) else if c < 0x246 then if c < 0x245 then
    if c < 0x244 then c - 0xC3 else c + 0x45 else c + 0x47 else if c < 0x250 then (if c % 2 == 0 then c + 1 else c) else c
  }

  function FoldFullFrom0345(c: uint32): (r: uint32)
    requires 0x345 <= c < 0x410
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x3B1 then if c < 0x38B then if c < 0x37F then if c < 0x374 then if c < 0x370 then if c < 0x346 then c + 0x74 else c else (if c % 2 == 0 then
    c + 1 else c) else if c < 0x378 then if c < 0x376 then c else (if c % 2 == 0 then c + 1 else c) else c else if c < 0x387 then if c < 0x386 then if
    c < 0x380 then c + 0x74 else c else c + 0x26 else if c < 0x388 then c else c + 0x25 else if c < 0x391 then if c < 0x38E then if c == 0x38C then c + 0x40
    else c else if c < 0x390 then c + 0x3F else 0 else if c < 0x3AC then if c == 0x3A2 then c else c + 0x20 else if c < 0x3B0 then c else 0 else if c < 0x3F1
    then if c < 0x3D2 then if c < 0x3CF then if c < 0x3C4 then if c < 0x3C2 then c else (if c % 2 == 0 then c + 1 else c) else c else if c < 0x3D1 then if
    c < 0x3D0 then c + 8 else c - 0x1E else c - 0x19 else if c < 0x3D7 then if c < 0x3D6 then if c < 0x3D5 then c else c - 0xF else c - 0x16 else if
    c < 0x3F0 then (if c % 2 == 0 then c + 1 else c) else c - 0x36 else if c < 0x3F9 then if c < 0x3F5 then if c < 0x3F4 then if c < 0x3F2 then c - 0x30 else
    c else c - 0x3C else if c < 0x3F6 then c - 0x40 else (if c % 2 == 1 then c + 1 else c) else if c < 0x3FD then if c < 0x3FC then if c < 0x3FA then c - 7
    else (if c % 2 == 0 then c + 1 else c) else c else if c < 0x400 then c - 0x82 else c + 0x50
  }

  function FoldFullFrom0410(c: uint32): (r: uint32)
    requires 0x410 <= c < 0x1F10
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1C81 then if c < 0x587 then if c < 0x4C1 then if c < 0x482 then if c < 0x460 then if c < 0x430 then c + 0x20 else c else (if c % 2 == 0 then
    c + 1 else c) else if c < 0x4C0 then if c < 0x48A then c else (if c % 2 == 0 then c + 1 else c) else c + 0xF else if c < 0x531 then if c < 0x530 then if
    c < 0x4CF then (if c % 2 == 1 then c + 1 else c) else (if c % 2 == 0 then c + 1 else c) else c else if c < 0x557 then c + 0x30 else c else if c < 0x10CD
    then if c < 0x10C6 then if c < 0x10A0 then if c < 0x588 then 0 else c else c + 0x1C60 else if c == 0x10C7 then c + 0x1C60 else c else if c < 0x13FE then
    if c < 0x13F8 then if c < 0x10CE then c + 0x1C60 else c else c - 8 else if c < 0x1C80 then c else c - 0x184E else if c < 0x1CBD then if c < 0x1C88 then
    if c < 0x1C85 then if c < 0x1C83 then if c < 0x1C82 then c - 0x184D else c - 0x1844 else c - 0x1842 else if c < 0x1C87 then if c < 0x1C86 then c - 0x1843
    else c - 0x183C else c - 0x1824 else if c < 0x1C90 then if c < 0x1C8B then if c < 0x1C89 then c + 0x89C3 else (if c % 2 == 1 then c + 1 else c) else c
    else if c < 0x1CBB then c - 0xBC0 else c else if c < 0x1E9C then if c < 0x1E96 then if c < 0x1E00 then if c < 0x1CC0 then c - 0xBC0 else c else (if
    c % 2 == 0 then c + 1 else c) else if c < 0x1E9B then 0 else c - 0x3A else if c < 0x1F00 then if c < 0x1E9F then if c < 0x1E9E then c else 0 else (if
    c % 2 == 0 then c + 1 else c) else if c < 0x1F08 then c else c - 8
  }

  function FoldFullFrom1F10(c: uint32): (r: uint32)
    requires 0x1F10 <= c < 0x1FCC
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1F5D then if c < 0x1F52 then if c < 0x1F40 then if c < 0x1F28 then if c < 0x1F1E then if c < 0x1F18 then c else c - 8 else c else if c < 0x1F38
    then if c < 0x1F30 then c - 8 else c else c - 8 else if c < 0x1F50 then if c < 0x1F4E then if c < 0x1F48 then c else c - 8 else c else if c < 0x1F51 then
    0 else c else if c < 0x1F57 then if c < 0x1F55 then if c == 0x1F53 then c else 0 else if c < 0x1F56 then c else 0 else if c < 0x1F5B then if c == 0x1F59
    then c - 8 else c else if c < 0x1F5C then c - 8 else c else if c < 0x1FB8 then if c < 0x1F80 then if c < 0x1F60 then if c == 0x1F5E then c else c - 8
    else if c < 0x1F70 then if c < 0x1F68 then c else c - 8 else c else if c < 0x1FB5 then if c < 0x1FB2 then if c < 0x1FB0 then 0 else c else 0 else if
    c < 0x1FB6 then c else 0 else if c < 0x1FBF then if c < 0x1FBD then if c < 0x1FBC then if c < 0x1FBA then c - 8 else c - 0x4A else 0 else if c < 0x1FBE
    then c else c - 0x1C05 else if c < 0x1FC6 then if c < 0x1FC5 then if c < 0x1FC2 then c else 0 else c else if c < 0x1FC8 then 0 else c - 0x56
  }

  function FoldFullFrom1FCC(c: uint32): (r: uint32)
    requires 0x1FCC <= c < 0x2C6D
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x2126 then if c < 0x1FE8 then if c < 0x1FDA then if c < 0x1FD4 then if c < 0x1FD2 then if c < 0x1FCD then 0 else c else 0 else if c < 0x1FD8 then
    if c < 0x1FD6 then c else 0 else c - 8 else if c < 0x1FE5 then if c < 0x1FE2 then if c < 0x1FDC then c - 0x64 else c else 0 else if c < 0x1FE6 then c
    else 0 else if c < 0x1FF6 then if c < 0x1FED then if c < 0x1FEC then if c < 0x1FEA then c - 8 else c - 0x70 else c - 7 else if c < 0x1FF5 then if
    c < 0x1FF2 then c else 0 else c else if c < 0x1FFC then if c < 0x1FFA then if c < 0x1FF8 then 0 else c - 0x80 else c - 0x7E else if c < 0x1FFD then 0
    else c else if c < 0x24B6 then if c < 0x2133 then if c < 0x212B then if c < 0x212A then if c < 0x2127 then c - 0x1D5D else c else c - 0x20BF else if
    c < 0x2132 then if c < 0x212C then c - 0x2046 else c else c + 0x1C else if c < 0x2183 then if c < 0x2170 then if c < 0x2160 then c else c + 0x10 else c
    else if c < 0x2185 then (if c % 2 == 1 then c + 1 else c) else c else if c < 0x2C62 then if c < 0x2C30 then if c < 0x2C00 then if c < 0x24D0 then
    c + 0x1A else c else c + 0x30 else if c < 0x2C60 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0x2C65 then if c < 0x2C64 then if c < 0x2C63
    then c - 0x29F7 else c - 0xEE6 else c - 0x29E7 else if c < 0x2C67 then c else (if c % 2 == 1 then c + 1 else c)
  }

  function FoldFullFrom2C6D(c: uint32): (r: uint32)
    requires 0x2C6D <= c < 0xA7B4
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0xA770 then if c < 0x2CEF then if c < 0x2C77 then if c < 0x2C70 then if c < 0x2C6F then if c < 0x2C6E then c - 0x2A1C else c - 0x29FD else
    c - 0x2A1F else if c < 0x2C74 then if c < 0x2C71 then c - 0x2A1E else (if c % 2 == 0 then c + 1 else c) else (if c % 2 == 1 then c + 1 else c) else if
    c < 0x2CE4 then if c < 0x2C80 then if c < 0x2C7E then c else c - 0x2A3F else (if c % 2 == 0 then c + 1 else c) else if c < 0x2CEB then c else (if
    c % 2 == 1 then c + 1 else c) else if c < 0xA680 then if c < 0xA640 then if c < 0x2CF4 then if c < 0x2CF2 then c else (if c % 2 == 0 then c + 1 else c)
    else c else if c < 0xA66E then (if c % 2 == 0 then c + 1 else c) else c else if c < 0xA730 then if c < 0xA722 then if c < 0xA69C then (if c % 2 == 0 then
    c + 1 else c) else c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA732 then c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA7AA then if
    c < 0xA78D then if c < 0xA77E then if c < 0xA77D then if c < 0xA779 then c else (if c % 2 == 1 then c + 1 else c) else c - 0x8A04 else if c < 0xA78B then
    if c < 0xA788 then (if c % 2 == 0 then c + 1 else c) else c else (if c % 2 == 1 then c + 1 else c) else if c < 0xA794 then if c < 0xA790 then if
    c < 0xA78E then c - 0xA528 else c else (if c % 2 == 0 then c + 1 else c) else if c < 0xA796 then c else (if c % 2 == 0 then c + 1 else c) else if
    c < 0xA7AF then if c < 0xA7AD then if c < 0xA7AC then if c < 0xA7AB then c - 0xA544 else c - 0xA54F else c - 0xA54B else if c < 0xA7AE then c - 0xA541
    else c - 0xA544 else if c < 0xA7B2 then if c < 0xA7B1 then if c < 0xA7B0 then c else c - 0xA512 else c - 0xA52A else if c < 0xA7B3 then c - 0xA515 else
    c + 0x3A0
  }

  function FoldFullFromA7B4(c: uint32): (r: uint32)
    requires 0xA7B4 <= c < 0x110000 && !(0xD800 <= c < 0xE000)
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x104D4 then if c < 0xAB70 then if c < 0xA7CC then if c < 0xA7C6 then if c < 0xA7C5 then if c < 0xA7C4 then (if c % 2 == 0 then c + 1 else c) else
    c - 0x30 else c - 0xA543 else if c < 0xA7CB then if c < 0xA7C7 then c - 0x8A38 else (if c % 2 == 1 then c + 1 else c) else c - 0xA567 else if c < 0xA7F5
    then if c < 0xA7DD then if c < 0xA7DC then (if c % 2 == 0 then c + 1 else c) else c - 0xA641 else c else if c < 0xA7F7 then (if c % 2 == 1 then c + 1
    else c) else c else if c < 0xFF21 then if c < 0xFB07 then if c < 0xFB00 then if c < 0xABC0 then c - 0x97D0 else c else 0 else if c < 0xFB18 then if
    c < 0xFB13 then c else 0 else c else if c < 0x10428 then if c < 0x10400 then if c < 0xFF3B then c + 0x20 else c else c + 0x28 else if c < 0x104B0 then c
    else c + 0x28 else if c < 0x10D50 then if c < 0x10593 then if c < 0x1057C then if c < 0x1057B then if c < 0x10570 then c else c + 0x27 else c else if
    c == 0x1058B then c else c + 0x27 else if c < 0x10C80 then if c < 0x10596 then if c < 0x10594 then c else c + 0x27 else c else if c < 0x10CB3 then
    c + 0x40 else c else if c < 0x16E60 then if c < 0x118C0 then if c < 0x118A0 then if c < 0x10D66 then c + 0x20 else c else c + 0x20 else if c < 0x16E40
    then c else c + 0x20 else if c < 0x1E900 then if c < 0x16EB9 then if c < 0x16EA0 then c else c + 0x1B else c else if c < 0x1E922 then c + 0x22 else c
  }

  // The same with C and F. 0: it becomes several characters, those of FoldLong.
  function FoldFull(c: uint32): (r: uint32)
    requires c < 0xD800 || 0xE000 <= c < 0x110000
    ensures r < 0xD800 || 0xE000 <= r < 0x110000
  {
    if c < 0x1F10 then if c < 0x345 then if c < 0x1A0 then FoldFullFrom0000(c) else FoldFullFrom01A0(c) else if c < 0x410 then FoldFullFrom0345(c) else
    FoldFullFrom0410(c) else if c < 0x2C6D then if c < 0x1FCC then FoldFullFrom1F10(c) else FoldFullFrom1FCC(c) else if c < 0xA7B4 then FoldFullFrom2C6D(c)
    else FoldFullFromA7B4(c)
  }

  function FoldLongFrom0000(c: uint32): string
  {
    if c < 0x1E98 then if c < 0x390 then if c < 0x149 then if c < 0x130 then if c == 0xDF then "\U{73}\U{73}" else "" else if c < 0x131 then "\U{69}\U{307}"
    else "" else if c < 0x1F0 then if c < 0x14A then "\U{2BC}\U{6E}" else "" else if c < 0x1F1 then "\U{6A}\U{30C}" else "" else if c < 0x587 then if
    c < 0x3B0 then if c < 0x391 then "\U{3B9}\U{308}\U{301}" else "" else if c < 0x3B1 then "\U{3C5}\U{308}\U{301}" else "" else if c < 0x1E96 then if
    c < 0x588 then "\U{565}\U{582}" else "" else if c < 0x1E97 then "\U{68}\U{331}" else "\U{74}\U{308}" else if c < 0x1F52 then if c < 0x1E9E then if
    c < 0x1E9A then if c < 0x1E99 then "\U{77}\U{30A}" else "\U{79}\U{30A}" else if c < 0x1E9B then "\U{61}\U{2BE}" else "" else if c < 0x1F50 then if
    c < 0x1E9F then "\U{73}\U{73}" else "" else if c < 0x1F51 then "\U{3C5}\U{313}" else "" else if c < 0x1F56 then if c < 0x1F54 then if c < 0x1F53 then
    "\U{3C5}\U{313}\U{300}" else "" else if c < 0x1F55 then "\U{3C5}\U{313}\U{301}" else "" else if c < 0x1F80 then if c < 0x1F57 then
    "\U{3C5}\U{313}\U{342}" else "" else if c < 0x1F81 then "\U{1F00}\U{3B9}" else "\U{1F01}\U{3B9}"
  }

  function FoldLongFrom1F82(c: uint32): string
  {
    if c < 0x1F93 then if c < 0x1F8B then if c < 0x1F87 then if c < 0x1F85 then if c < 0x1F84 then if c < 0x1F83 then "\U{1F02}\U{3B9}" else
    "\U{1F03}\U{3B9}" else "\U{1F04}\U{3B9}" else if c < 0x1F86 then "\U{1F05}\U{3B9}" else "\U{1F06}\U{3B9}" else if c < 0x1F89 then if c < 0x1F88 then
    "\U{1F07}\U{3B9}" else "\U{1F00}\U{3B9}" else if c < 0x1F8A then "\U{1F01}\U{3B9}" else "\U{1F02}\U{3B9}" else if c < 0x1F8F then if c < 0x1F8D then if
    c < 0x1F8C then "\U{1F03}\U{3B9}" else "\U{1F04}\U{3B9}" else if c < 0x1F8E then "\U{1F05}\U{3B9}" else "\U{1F06}\U{3B9}" else if c < 0x1F91 then if
    c < 0x1F90 then "\U{1F07}\U{3B9}" else "\U{1F20}\U{3B9}" else if c < 0x1F92 then "\U{1F21}\U{3B9}" else "\U{1F22}\U{3B9}" else if c < 0x1F9B then if
    c < 0x1F97 then if c < 0x1F95 then if c < 0x1F94 then "\U{1F23}\U{3B9}" else "\U{1F24}\U{3B9}" else if c < 0x1F96 then "\U{1F25}\U{3B9}" else
    "\U{1F26}\U{3B9}" else if c < 0x1F99 then if c < 0x1F98 then "\U{1F27}\U{3B9}" else "\U{1F20}\U{3B9}" else if c < 0x1F9A then "\U{1F21}\U{3B9}" else
    "\U{1F22}\U{3B9}" else if c < 0x1F9F then if c < 0x1F9D then if c < 0x1F9C then "\U{1F23}\U{3B9}" else "\U{1F24}\U{3B9}" else if c < 0x1F9E then
    "\U{1F25}\U{3B9}" else "\U{1F26}\U{3B9}" else if c < 0x1FA1 then if c < 0x1FA0 then "\U{1F27}\U{3B9}" else "\U{1F60}\U{3B9}" else if c < 0x1FA2 then
    "\U{1F61}\U{3B9}" else "\U{1F62}\U{3B9}"
  }

  function FoldLongFrom1FA3(c: uint32): string
  {
    if c < 0x1FB5 then if c < 0x1FAC then if c < 0x1FA8 then if c < 0x1FA6 then if c < 0x1FA5 then if c < 0x1FA4 then "\U{1F63}\U{3B9}" else
    "\U{1F64}\U{3B9}" else "\U{1F65}\U{3B9}" else if c < 0x1FA7 then "\U{1F66}\U{3B9}" else "\U{1F67}\U{3B9}" else if c < 0x1FAA then if c < 0x1FA9 then
    "\U{1F60}\U{3B9}" else "\U{1F61}\U{3B9}" else if c < 0x1FAB then "\U{1F62}\U{3B9}" else "\U{1F63}\U{3B9}" else if c < 0x1FB0 then if c < 0x1FAE then if
    c < 0x1FAD then "\U{1F64}\U{3B9}" else "\U{1F65}\U{3B9}" else if c < 0x1FAF then "\U{1F66}\U{3B9}" else "\U{1F67}\U{3B9}" else if c < 0x1FB3 then if
    c < 0x1FB2 then "" else "\U{1F70}\U{3B9}" else if c < 0x1FB4 then "\U{3B1}\U{3B9}" else "\U{3AC}\U{3B9}" else if c < 0x1FC4 then if c < 0x1FBC then if
    c < 0x1FB7 then if c < 0x1FB6 then "" else "\U{3B1}\U{342}" else if c < 0x1FB8 then "\U{3B1}\U{342}\U{3B9}" else "" else if c < 0x1FC2 then if c < 0x1FBD
    then "\U{3B1}\U{3B9}" else "" else if c < 0x1FC3 then "\U{1F74}\U{3B9}" else "\U{3B7}\U{3B9}" else if c < 0x1FC8 then if c < 0x1FC6 then if c < 0x1FC5
    then "\U{3AE}\U{3B9}" else "" else if c < 0x1FC7 then "\U{3B7}\U{342}" else "\U{3B7}\U{342}\U{3B9}" else if c < 0x1FCD then if c < 0x1FCC then "" else
    "\U{3B7}\U{3B9}" else if c < 0x1FD2 then "" else "\U{3B9}\U{308}\U{300}"
  }

  function FoldLongFrom1FD3(c: uint32): string
  {
    if c < 0x1FF7 then if c < 0x1FE6 then if c < 0x1FE2 then if c < 0x1FD7 then if c < 0x1FD6 then if c < 0x1FD4 then "\U{3B9}\U{308}\U{301}" else "" else
    "\U{3B9}\U{342}" else if c < 0x1FD8 then "\U{3B9}\U{308}\U{342}" else "" else if c < 0x1FE4 then if c < 0x1FE3 then "\U{3C5}\U{308}\U{300}" else
    "\U{3C5}\U{308}\U{301}" else if c < 0x1FE5 then "\U{3C1}\U{313}" else "" else if c < 0x1FF3 then if c < 0x1FE8 then if c < 0x1FE7 then "\U{3C5}\U{342}"
    else "\U{3C5}\U{308}\U{342}" else if c < 0x1FF2 then "" else "\U{1F7C}\U{3B9}" else if c < 0x1FF5 then if c < 0x1FF4 then "\U{3C9}\U{3B9}" else
    "\U{3CE}\U{3B9}" else if c < 0x1FF6 then "" else "\U{3C9}\U{342}" else if c < 0xFB05 then if c < 0xFB01 then if c < 0x1FFD then if c < 0x1FFC then if
    c < 0x1FF8 then "\U{3C9}\U{342}\U{3B9}" else "" else "\U{3C9}\U{3B9}" else if c < 0xFB00 then "" else "\U{66}\U{66}" else if c < 0xFB03 then if
    c < 0xFB02 then "\U{66}\U{69}" else "\U{66}\U{6C}" else if c < 0xFB04 then "\U{66}\U{66}\U{69}" else "\U{66}\U{66}\U{6C}" else if c < 0xFB15 then if
    c < 0xFB13 then if c < 0xFB07 then "\U{73}\U{74}" else "" else if c < 0xFB14 then "\U{574}\U{576}" else "\U{574}\U{565}" else if c < 0xFB17 then if
    c < 0xFB16 then "\U{574}\U{56B}" else "\U{57E}\U{576}" else if c < 0xFB18 then "\U{574}\U{56D}" else ""
  }

  // What one character becomes, when that is several. Otherwise empty.
  function FoldLong(c: uint32): string
  {
    if c < 0x1FA3 then if c < 0x1F82 then FoldLongFrom0000(c) else FoldLongFrom1F82(c) else if c < 0x1FD3 then FoldLongFrom1FA3(c) else FoldLongFrom1FD3(c)
  }

  opaque function KindFrom0000(c: uint32): uint16
  {
    if c < 0x33D then if c < 0x321 then if c < 0x31A then if c < 0x315 then if c < 0x300 then 0 else 0xE6 else if c < 0x316 then 0xE8 else 0xDC else if
    c < 0x31C then if c < 0x31B then 0xE8 else 0xD8 else 0xDC else if c < 0x329 then if c < 0x327 then if c < 0x323 then 0xCA else 0xDC else 0xCA else if
    c < 0x339 then if c < 0x334 then 0xDC else 1 else 0xDC else if c < 0x34F then if c < 0x347 then if c == 0x345 then 0xF0 else 0xE6 else if c < 0x34D then
    if c < 0x34A then 0xDC else 0xE6 else 0xDC else if c < 0x357 then if c < 0x353 then if c < 0x350 then 0 else 0xE6 else 0xDC else if c < 0x359 then if
    c < 0x358 then 0xE6 else 0xE8 else 0xDC
  }

  opaque function KindFrom035B(c: uint32): uint16
  {
    if c < 0x388 then if c < 0x370 then if c < 0x360 then if c < 0x35D then if c < 0x35C then 0xE6 else 0xE9 else if c < 0x35F then 0xEA else 0xE9 else if
    c < 0x363 then if c < 0x362 then 0xEA else 0xE9 else 0xE6 else if c < 0x37E then if c == 0x374 then 0x100 else 0 else if c < 0x387 then if c < 0x37F then
    0x100 else 0 else 0x100 else if c < 0x597 then if c < 0x591 then if c < 0x488 then if c < 0x483 then 0 else 0xE6 else 0 else if c < 0x596 then if
    c < 0x592 then 0xDC else 0xE6 else 0xDC else if c < 0x59C then if c < 0x59B then if c < 0x59A then 0xE6 else 0xDE else 0xDC else if c < 0x5A8 then if
    c < 0x5A2 then 0xE6 else 0xDC else 0xE6
  }

  opaque function KindFrom05AA(c: uint32): uint16
  {
    if c < 0x5B8 then if c < 0x5B2 then if c < 0x5AF then if c < 0x5AD then if c < 0x5AB then 0xDC else 0xE6 else if c < 0x5AE then 0xDE else 0xE4 else if
    c < 0x5B1 then if c < 0x5B0 then 0xE6 else 0xA else 0xB else if c < 0x5B5 then if c < 0x5B4 then if c < 0x5B3 then 0xC else 0xD else 0xE else if
    c < 0x5B7 then if c < 0x5B6 then 0xF else 0x10 else 0x11 else if c < 0x5BF then if c < 0x5BC then if c < 0x5BB then if c < 0x5B9 then 0x12 else 0x13 else
    0x14 else if c < 0x5BE then if c < 0x5BD then 0x15 else 0x16 else 0 else if c < 0x5C2 then if c < 0x5C1 then if c < 0x5C0 then 0x17 else 0 else 0x18 else
    if c < 0x5C4 then if c < 0x5C3 then 0x19 else 0 else 0xE6
  }

  opaque function KindFrom05C5(c: uint32): uint16
  {
    if c < 0x64F then if c < 0x61A then if c < 0x610 then if c < 0x5C7 then if c < 0x5C6 then 0xDC else 0 else if c < 0x5C8 then 0x12 else 0 else if
    c < 0x619 then if c < 0x618 then 0xE6 else 0x1E else 0x1F else if c < 0x64C then if c < 0x64B then if c < 0x61B then 0x20 else 0 else 0x1B else if
    c < 0x64E then if c < 0x64D then 0x1C else 0x1D else 0x1E else if c < 0x657 then if c < 0x652 then if c < 0x651 then if c < 0x650 then 0x1F else 0x20
    else 0x21 else if c < 0x655 then if c < 0x653 then 0x22 else 0xE6 else 0xDC else if c < 0x65F then if c == 0x65C then 0xDC else 0xE6 else if c < 0x670
    then if c < 0x660 then 0xDC else 0 else 0x23
  }

  opaque function KindFrom0671(c: uint32): uint16
  {
    if c < 0x711 then if c < 0x6E7 then if c < 0x6E3 then if c < 0x6DD then if c < 0x6D6 then 0 else 0xE6 else if c < 0x6DF then 0 else 0xE6 else if
    c < 0x6E5 then if c < 0x6E4 then 0xDC else 0xE6 else 0 else if c < 0x6EB then if c < 0x6EA then if c < 0x6E9 then 0xE6 else 0 else 0xDC else if c < 0x6EE
    then if c < 0x6ED then 0xE6 else 0xDC else 0 else if c < 0x735 then if c < 0x731 then if c < 0x730 then if c < 0x712 then 0x24 else 0 else 0xE6 else if
    c < 0x734 then if c < 0x732 then 0xDC else 0xE6 else 0xDC else if c < 0x73B then if c < 0x73A then if c < 0x737 then 0xE6 else 0xDC else 0xE6 else if
    c == 0x73D then 0xE6 else 0xDC
  }

  opaque function KindFrom073F(c: uint32): uint16
  {
    if c < 0x7F4 then if c < 0x748 then if c < 0x745 then if c < 0x743 then if c < 0x742 then 0xE6 else 0xDC else if c < 0x744 then 0xE6 else 0xDC else if
    c == 0x746 then 0xDC else 0xE6 else if c < 0x7EB then if c < 0x74B then if c < 0x749 then 0xDC else 0xE6 else 0 else if c == 0x7F2 then 0xDC else 0xE6
    else if c < 0x824 then if c < 0x816 then if c == 0x7FD then 0xDC else 0 else if c == 0x81A then 0 else 0xE6 else if c < 0x829 then if c < 0x828 then if
    c < 0x825 then 0 else 0xE6 else 0 else if c < 0x859 then if c < 0x82E then 0xE6 else 0 else 0xDC
  }

  opaque function KindFrom085C(c: uint32): uint16
  {
    if c < 0x8E9 then if c < 0x8D4 then if c < 0x8A0 then if c < 0x899 then if c < 0x897 then 0 else 0xE6 else if c < 0x89C then 0xDC else 0xE6 else if
    c < 0x8CF then if c < 0x8CA then 0 else 0xE6 else 0xDC else if c < 0x8E4 then if c < 0x8E3 then if c < 0x8E2 then 0xE6 else 0 else 0xDC else if
    c == 0x8E6 then 0xDC else 0xE6 else if c < 0x8F3 then if c < 0x8F0 then if c < 0x8ED then if c < 0x8EA then 0xDC else 0xE6 else 0xDC else if c < 0x8F2
    then if c < 0x8F1 then 0x1B else 0x1C else 0x1D else if c < 0x8F9 then if c == 0x8F6 then 0xDC else 0xE6 else if c < 0x900 then if c < 0x8FB then 0xDC
    else 0xE6 else 0
  }

  opaque function KindFrom093C(c: uint32): uint16
  {
    if c < 0x9BF then if c < 0x955 then if c < 0x951 then if c < 0x94D then if c < 0x93D then 7 else 0 else if c < 0x94E then 9 else 0 else if c == 0x952
    then 0xDC else 0xE6 else if c < 0x9BC then if c < 0x960 then if c < 0x958 then 0 else 0x100 else 0 else if c < 0x9BE then if c < 0x9BD then 7 else 0 else
    0x100 else if c < 0x9DE then if c < 0x9D7 then if c == 0x9CD then 9 else 0 else if c < 0x9DC then if c < 0x9D8 then 0x100 else 0 else 0x100 else if
    c < 0x9FE then if c == 0x9DF then 0x100 else 0 else if c < 0xA33 then if c < 0x9FF then 0xE6 else 0 else 0x100
  }

  opaque function KindFrom0A34(c: uint32): uint16
  {
    if c < 0xACD then if c < 0xA59 then if c < 0xA3D then if c < 0xA37 then if c < 0xA36 then 0 else 0x100 else if c < 0xA3C then 0 else 7 else if c == 0xA4D
    then 9 else 0 else if c < 0xA5F then if c < 0xA5E then if c < 0xA5C then 0x100 else 0 else 0x100 else if c == 0xABC then 7 else 0 else if c < 0xB4D then
    if c < 0xB3D then if c < 0xB3C then if c < 0xACE then 9 else 0 else 7 else if c == 0xB3E then 0x100 else 0 else if c < 0xB58 then if c < 0xB56 then if
    c < 0xB4E then 9 else 0 else 0x100 else if c < 0xB5E then if c < 0xB5C then 0 else 0x100 else 0
  }

  opaque function KindFrom0BBE(c: uint32): uint16
  {
    if c < 0xCBC then if c < 0xC3D then if c < 0xBD7 then if c < 0xBCD then if c < 0xBBF then 0x100 else 0 else if c < 0xBCE then 9 else 0 else if c < 0xC3C
    then if c < 0xBD8 then 0x100 else 0 else 7 else if c < 0xC55 then if c == 0xC4D then 9 else 0 else if c < 0xC57 then if c < 0xC56 then 0x54 else 0x5B
    else 0 else if c < 0xCD5 then if c < 0xCC3 then if c < 0xCC2 then if c < 0xCBD then 7 else 0 else 0x100 else if c == 0xCCD then 9 else 0 else if
    c < 0xD3D then if c < 0xD3B then if c < 0xCD7 then 0x100 else 0 else 9 else if c == 0xD3E then 0x100 else 0
  }

  opaque function KindFrom0D4D(c: uint32): uint16
  {
    if c < 0xE48 then if c < 0xDD0 then if c < 0xDCA then if c < 0xD57 then if c < 0xD4E then 9 else 0 else if c < 0xD58 then 0x100 else 0 else if c < 0xDCF
    then if c < 0xDCB then 9 else 0 else 0x100 else if c < 0xE38 then if c == 0xDDF then 0x100 else 0 else if c < 0xE3B then if c < 0xE3A then 0x67 else 9
    else 0 else if c < 0xECC then if c < 0xEBA then if c < 0xEB8 then if c < 0xE4C then 0x6B else 0 else 0x76 else if c < 0xEC8 then if c < 0xEBB then 9 else
    0 else 0x7A else if c < 0xF35 then if c < 0xF1A then if c < 0xF18 then 0 else 0xDC else 0 else if c == 0xF36 then 0 else 0xDC
  }

  opaque function KindFrom0F38(c: uint32): uint16
  {
    if c < 0xF69 then if c < 0xF52 then if c < 0xF44 then if c < 0xF3A then if c < 0xF39 then 0 else 0xD8 else if c < 0xF43 then 0 else 0x100 else if
    c == 0xF4D then 0x100 else 0 else if c < 0xF58 then if c < 0xF57 then if c < 0xF53 then 0x100 else 0 else 0x100 else if c == 0xF5C then 0x100 else 0 else
    if c < 0xF75 then if c < 0xF72 then if c < 0xF71 then if c < 0xF6A then 0x100 else 0 else 0x81 else if c < 0xF74 then if c < 0xF73 then 0x82 else 0x100
    else 0x84 else if c < 0xF79 then if c == 0xF77 then 0 else 0x100 else if c < 0xF7E then if c < 0xF7A then 0 else 0x82 else 0
  }

  opaque function KindFrom0F80(c: uint32): uint16
  {
    if c < 0xFA7 then if c < 0xF93 then if c < 0xF85 then if c < 0xF82 then if c < 0xF81 then 0x82 else 0x100 else if c < 0xF84 then 0xE6 else 9 else if
    c < 0xF88 then if c < 0xF86 then 0 else 0xE6 else 0 else if c < 0xF9E then if c < 0xF9D then if c < 0xF94 then 0x100 else 0 else 0x100 else if c == 0xFA2
    then 0x100 else 0 else if c < 0xFC6 then if c < 0xFAD then if c < 0xFAC then if c < 0xFA8 then 0x100 else 0 else 0x100 else if c == 0xFB9 then 0x100 else
    0 else if c < 0x102F then if c < 0x102E then if c < 0xFC7 then 0xDC else 0 else 0x100 else if c == 0x1037 then 7 else 0
  }

  opaque function KindFrom1039(c: uint32): uint16
  {
    if c < 0x1735 then if c < 0x11C3 then if c < 0x1161 then if c < 0x108D then if c < 0x103B then 9 else 0 else if c < 0x108E then 0xDC else 0 else if
    c < 0x11A8 then if c < 0x1176 then 0x100 else 0 else 0x100 else if c < 0x1714 then if c < 0x1360 then if c < 0x135D then 0 else 0xE6 else 0 else if
    c < 0x1734 then if c < 0x1716 then 9 else 0 else 9 else if c < 0x18AA then if c < 0x17DD then if c == 0x17D2 then 9 else 0 else if c < 0x18A9 then if
    c < 0x17DE then 0xE6 else 0 else 0xE4 else if c < 0x193B then if c < 0x193A then if c < 0x1939 then 0 else 0xDE else 0xE6 else if c < 0x1A17 then if
    c < 0x193C then 0xDC else 0 else 0xE6
  }

  opaque function KindFrom1A18(c: uint32): uint16
  {
    if c < 0x1ABF then if c < 0x1A80 then if c < 0x1A75 then if c < 0x1A60 then if c < 0x1A19 then 0xDC else 0 else if c < 0x1A61 then 9 else 0 else if
    c < 0x1A7F then if c < 0x1A7D then 0xE6 else 0 else 0xDC else if c < 0x1ABB then if c < 0x1AB5 then if c < 0x1AB0 then 0 else 0xE6 else 0xDC else if
    c < 0x1ABE then if c < 0x1ABD then 0xE6 else 0xDC else 0 else if c < 0x1ADD then if c < 0x1AC5 then if c < 0x1AC3 then if c < 0x1AC1 then 0xDC else 0xE6
    else 0xDC else if c == 0x1ACA then 0xDC else 0xE6 else if c < 0x1AE6 then if c < 0x1AE0 then if c < 0x1ADE then 0xDC else 0 else 0xE6 else if c < 0x1AEB
    then if c < 0x1AE7 then 0xDC else 0xE6 else 0xEA
  }

  opaque function KindFrom1AEC(c: uint32): uint16
  {
    if c < 0x1BE7 then if c < 0x1B6C then if c < 0x1B44 then if c < 0x1B35 then if c < 0x1B34 then 0 else 7 else if c < 0x1B36 then 0x100 else 0 else if
    c < 0x1B6B then if c < 0x1B45 then 9 else 0 else 0xE6 else if c < 0x1BAA then if c < 0x1B74 then if c < 0x1B6D then 0xDC else 0xE6 else 0 else if
    c < 0x1BE6 then if c < 0x1BAC then 9 else 0 else 7 else if c < 0x1CD3 then if c < 0x1C37 then if c < 0x1BF4 then if c < 0x1BF2 then 0 else 9 else 0 else
    if c < 0x1CD0 then if c < 0x1C38 then 7 else 0 else 0xE6 else if c < 0x1CDA then if c < 0x1CD5 then if c < 0x1CD4 then 0 else 1 else 0xDC else if
    c < 0x1CE0 then if c < 0x1CDC then 0xE6 else 0xDC else 0xE6
  }

  opaque function KindFrom1CE1(c: uint32): uint16
  {
    if c < 0x1DCB then if c < 0x1CF8 then if c < 0x1CEE then if c < 0x1CE9 then if c < 0x1CE2 then 0 else 1 else if c < 0x1CED then 0 else 0xDC else if
    c == 0x1CF4 then 0xE6 else 0 else if c < 0x1DC2 then if c < 0x1DC0 then if c < 0x1CFA then 0xE6 else 0 else 0xE6 else if c < 0x1DCA then if c < 0x1DC3
    then 0xDC else 0xE6 else 0xDC else if c < 0x1DF6 then if c < 0x1DCF then if c < 0x1DCE then if c < 0x1DCD then 0xE6 else 0xEA else 0xD6 else if
    c < 0x1DD1 then if c < 0x1DD0 then 0xDC else 0xCA else 0xE6 else if c < 0x1DFA then if c < 0x1DF9 then if c < 0x1DF7 then 0xE8 else 0xE4 else 0xDC else
    if c < 0x1DFC then if c < 0x1DFB then 0xDA else 0xE6 else 0xE9
  }

  opaque function KindFrom1DFD(c: uint32): uint16
  {
    if c < 0x1F7A then if c < 0x1F74 then if c < 0x1F71 then if c < 0x1DFF then if c < 0x1DFE then 0xDC else 0xE6 else if c < 0x1E00 then 0xDC else 0 else if
    c == 0x1F72 then 0 else 0x100 else if c < 0x1F77 then if c == 0x1F75 then 0x100 else 0 else if c == 0x1F78 then 0 else 0x100 else if c < 0x1FBC then if
    c < 0x1F7D then if c == 0x1F7B then 0x100 else 0 else if c < 0x1FBB then if c < 0x1F7E then 0x100 else 0 else 0x100 else if c < 0x1FC9 then if
    c == 0x1FBE then 0x100 else 0 else if c == 0x1FCA then 0 else 0x100
  }

  opaque function KindFrom1FCC(c: uint32): uint16
  {
    if c < 0x1FFB then if c < 0x1FEB then if c < 0x1FDC then if c < 0x1FD4 then if c < 0x1FD3 then 0 else 0x100 else if c < 0x1FDB then 0 else 0x100 else if
    c == 0x1FE3 then 0x100 else 0 else if c < 0x1FF0 then if c < 0x1FEE then if c < 0x1FEC then 0x100 else 0 else 0x100 else if c == 0x1FF9 then 0x100 else 0
    else if c < 0x20D0 then if c < 0x1FFE then if c == 0x1FFC then 0 else 0x100 else if c < 0x2002 then if c < 0x2000 then 0 else 0x100 else 0 else if
    c < 0x20D8 then if c < 0x20D4 then if c < 0x20D2 then 0xE6 else 1 else 0xE6 else if c < 0x20DD then if c < 0x20DB then 1 else 0xE6 else 0
  }

  opaque function KindFrom20E1(c: uint32): uint16
  {
    if c < 0x212C then if c < 0x20EC then if c < 0x20E8 then if c < 0x20E5 then if c < 0x20E2 then 0xE6 else 0 else if c < 0x20E7 then 1 else 0xE6 else if
    c < 0x20EA then if c < 0x20E9 then 0xDC else 0xE6 else 1 else if c < 0x2126 then if c < 0x20F1 then if c < 0x20F0 then 0xDC else 0xE6 else 0 else if
    c < 0x212A then if c < 0x2127 then 0x100 else 0 else 0x100 else if c < 0x2CF2 then if c < 0x2ADC then if c < 0x232B then if c < 0x2329 then 0 else 0x100
    else 0 else if c < 0x2CEF then if c < 0x2ADD then 0x100 else 0 else 0xE6 else if c < 0x2DE0 then if c == 0x2D7F then 9 else 0 else if c < 0x302A then if
    c < 0x2E00 then 0xE6 else 0 else 0xDA
  }

  opaque function KindFrom302B(c: uint32): uint16
  {
    if c < 0xA6F0 then if c < 0xA66F then if c < 0x3030 then if c < 0x302D then if c < 0x302C then 0xE4 else 0xE8 else if c < 0x302E then 0xDE else 0xE0 else
    if c < 0x309B then if c < 0x3099 then 0 else 8 else 0 else if c < 0xA67E then if c < 0xA674 then if c < 0xA670 then 0xE6 else 0 else 0xE6 else if
    c < 0xA6A0 then if c < 0xA69E then 0 else 0xE6 else 0 else if c < 0xA8C4 then if c < 0xA807 then if c < 0xA806 then if c < 0xA6F2 then 0xE6 else 0 else 9
    else if c == 0xA82C then 9 else 0 else if c < 0xA8F2 then if c < 0xA8E0 then if c < 0xA8C5 then 9 else 0 else 0xE6 else if c < 0xA92E then if c < 0xA92B
    then 0 else 0xDC else 0
  }

  opaque function KindFromA953(c: uint32): uint16
  {
    if c < 0xAABE then if c < 0xAAB1 then if c < 0xA9C0 then if c < 0xA9B3 then if c < 0xA954 then 9 else 0 else if c < 0xA9B4 then 7 else 0 else if
    c < 0xAAB0 then if c < 0xA9C1 then 9 else 0 else 0xE6 else if c < 0xAAB5 then if c < 0xAAB4 then if c < 0xAAB2 then 0 else 0xE6 else 0xDC else if
    c < 0xAAB9 then if c < 0xAAB7 then 0 else 0xE6 else 0 else if c < 0xABED then if c < 0xAAC2 then if c == 0xAAC0 then 0 else 0xE6 else if c == 0xAAF6 then
    9 else 0 else if c < 0xFA0E then if c < 0xF900 then if c < 0xABEE then 9 else 0 else 0x100 else if c == 0xFA10 then 0x100 else 0
  }

  opaque function KindFromFA12(c: uint32): uint16
  {
    if c < 0xFADA then if c < 0xFA23 then if c < 0xFA20 then if c < 0xFA15 then if c < 0xFA13 then 0x100 else 0 else if c < 0xFA1F then 0x100 else 0 else if
    c == 0xFA21 then 0 else 0x100 else if c < 0xFA2A then if c < 0xFA27 then if c < 0xFA25 then 0 else 0x100 else 0 else if c < 0xFA70 then if c < 0xFA6E
    then 0x100 else 0 else 0x100 else if c < 0xFB37 then if c < 0xFB1F then if c < 0xFB1E then if c < 0xFB1D then 0 else 0x100 else 0x1A else if c < 0xFB2A
    then if c < 0xFB20 then 0x100 else 0 else 0x100 else if c < 0xFB3E then if c < 0xFB3D then if c < 0xFB38 then 0 else 0x100 else 0 else if c == 0xFB3F
    then 0 else 0x100
  }

  opaque function KindFromFB42(c: uint32): uint16
  {
    if c < 0x10376 then if c < 0xFE2E then if c < 0xFB4F then if c < 0xFB45 then if c < 0xFB43 then 0 else 0x100 else if c < 0xFB46 then 0 else 0x100 else if
    c < 0xFE27 then if c < 0xFE20 then 0 else 0xE6 else 0xDC else if c < 0x101FE then if c < 0x101FD then if c < 0xFE30 then 0xE6 else 0 else 0xDC else if
    c == 0x102E0 then 0xDC else 0 else if c < 0x10A38 then if c < 0x10A0E then if c < 0x10A0D then if c < 0x1037B then 0xE6 else 0 else 0xDC else if
    c == 0x10A0F then 0xE6 else 0 else if c < 0x10A3B then if c < 0x10A3A then if c < 0x10A39 then 0xE6 else 1 else 0xDC else if c == 0x10A3F then 9 else 0
  }

  opaque function KindFrom10AE5(c: uint32): uint16
  {
    if c < 0x10F46 then if c < 0x10EAB then if c < 0x10D28 then if c < 0x10AE7 then if c < 0x10AE6 then 0xE6 else 0xDC else if c < 0x10D24 then 0 else 0xE6
    else if c < 0x10D6E then if c < 0x10D69 then 0 else 0xE6 else 0 else if c < 0x10EFC then if c < 0x10EFA then if c < 0x10EAD then 0xE6 else 0 else 0xDC
    else if c < 0x10F00 then if c < 0x10EFD then 0 else 0xDC else 0 else if c < 0x10F82 then if c < 0x10F4C then if c < 0x10F4B then if c < 0x10F48 then 0xDC
    else 0xE6 else 0xDC else if c < 0x10F51 then if c < 0x10F4D then 0xE6 else 0xDC else 0 else if c < 0x10F85 then if c == 0x10F83 then 0xDC else 0xE6 else
    if c < 0x11046 then if c < 0x10F86 then 0xDC else 0 else 9
  }

  opaque function KindFrom11047(c: uint32): uint16
  {
    if c < 0x11135 then if c < 0x110BB then if c < 0x11080 then if c < 0x11071 then if c < 0x11070 then 0 else 9 else if c < 0x1107F then 0 else 9 else if
    c < 0x110BA then if c < 0x110B9 then 0 else 9 else 7 else if c < 0x11127 then if c < 0x11103 then if c < 0x11100 then 0 else 0xE6 else 0 else if
    c < 0x11133 then if c < 0x11128 then 0x100 else 0 else 9 else if c < 0x111CB then if c < 0x111C0 then if c == 0x11173 then 7 else 0 else if c < 0x111CA
    then if c < 0x111C1 then 9 else 0 else 7 else if c < 0x11237 then if c < 0x11236 then if c < 0x11235 then 0 else 9 else 7 else if c < 0x112EA then if
    c < 0x112E9 then 0 else 7 else 9
  }

  opaque function KindFrom112EB(c: uint32): uint16
  {
    if c < 0x113B8 then if c < 0x11357 then if c < 0x1133F then if c < 0x1133D then if c < 0x1133B then 0 else 7 else if c < 0x1133E then 0 else 0x100 else
    if c == 0x1134D then 9 else 0 else if c < 0x1136D then if c < 0x11366 then if c < 0x11358 then 0x100 else 0 else 0xE6 else if c < 0x11375 then if
    c < 0x11370 then 0 else 0xE6 else 0 else if c < 0x113C5 then if c < 0x113BC then if c < 0x113BB then if c < 0x113B9 then 0x100 else 0 else 0x100 else if
    c == 0x113C2 then 0x100 else 0 else if c < 0x113CA then if c == 0x113C6 then 0 else 0x100 else if c < 0x113D1 then if c < 0x113CE then 0 else 9 else 0
  }

  opaque function KindFrom11442(c: uint32): uint16
  {
    if c < 0x114C3 then if c < 0x114B1 then if c < 0x1145E then if c < 0x11446 then if c < 0x11443 then 9 else 0 else if c < 0x11447 then 7 else 0 else if
    c < 0x114B0 then if c < 0x1145F then 0xE6 else 0 else 0x100 else if c < 0x114BD then if c == 0x114BA then 0x100 else 0 else if c < 0x114C2 then if
    c < 0x114BE then 0x100 else 0 else 9 else if c < 0x115C1 then if c < 0x115B0 then if c < 0x115AF then if c < 0x114C4 then 7 else 0 else 0x100 else if
    c < 0x115C0 then if c < 0x115BF then 0 else 9 else 7 else if c < 0x116B6 then if c == 0x1163F then 9 else 0 else if c < 0x116B8 then if c < 0x116B7 then
    9 else 7 else 0
  }

  opaque function KindFrom1172B(c: uint32): uint16
  {
    if c < 0x11A34 then if c < 0x1193D then if c < 0x1183B then if c < 0x11839 then if c < 0x1172C then 9 else 0 else if c < 0x1183A then 9 else 7 else if
    c == 0x11930 then 0x100 else 0 else if c < 0x11944 then if c < 0x11943 then if c < 0x1193F then 9 else 0 else 7 else if c == 0x119E0 then 9 else 0 else
    if c < 0x11C3F then if c < 0x11A48 then if c < 0x11A47 then if c < 0x11A35 then 9 else 0 else 9 else if c == 0x11A99 then 9 else 0 else if c < 0x11D43
    then if c < 0x11D42 then if c < 0x11C40 then 9 else 0 else 7 else if c < 0x11D46 then if c < 0x11D44 then 0 else 9 else 0
  }

  opaque function KindFrom11D97(c: uint32): uint16
  {
    if c < 0x16D69 then if c < 0x16130 then if c < 0x1611E then if c < 0x11F41 then if c < 0x11D98 then 9 else 0 else if c < 0x11F43 then 9 else 0 else if
    c < 0x1612F then if c < 0x1612A then 0x100 else 0 else 9 else if c < 0x16B30 then if c < 0x16AF5 then if c < 0x16AF0 then 0 else 1 else 0 else if
    c < 0x16D67 then if c < 0x16B37 then 0xE6 else 0 else 0x100 else if c < 0x1D165 then if c < 0x1BC9E then if c < 0x16FF2 then if c < 0x16FF0 then 0 else 6
    else 0 else if c < 0x1D15E then if c < 0x1BC9F then 1 else 0 else 0x100 else if c < 0x1D16D then if c < 0x1D16A then if c < 0x1D167 then 0xD8 else 1 else
    0 else if c < 0x1D173 then if c < 0x1D16E then 0xE2 else 0xD8 else 0
  }

  opaque function KindFrom1D17B(c: uint32): uint16
  {
    if c < 0x1E008 then if c < 0x1D1BB then if c < 0x1D18C then if c < 0x1D185 then if c < 0x1D183 then 0xDC else 0 else if c < 0x1D18A then 0xE6 else 0xDC
    else if c < 0x1D1AE then if c < 0x1D1AA then 0 else 0xE6 else 0 else if c < 0x1D245 then if c < 0x1D242 then if c < 0x1D1C1 then 0x100 else 0 else 0xE6
    else if c < 0x1E007 then if c < 0x1E000 then 0 else 0xE6 else 0 else if c < 0x1E026 then if c < 0x1E022 then if c < 0x1E01B then if c < 0x1E019 then 0xE6
    else 0 else 0xE6 else if c < 0x1E025 then if c < 0x1E023 then 0 else 0xE6 else 0 else if c < 0x1E090 then if c < 0x1E08F then if c < 0x1E02B then 0xE6
    else 0 else 0xE6 else if c < 0x1E137 then if c < 0x1E130 then 0 else 0xE6 else 0
  }

  opaque function KindFrom1E2AE(c: uint32): uint16
  {
    if c < 0x1E6E6 then if c < 0x1E4F0 then if c < 0x1E4EC then if c < 0x1E2EC then if c < 0x1E2AF then 0xE6 else 0 else if c < 0x1E2F0 then 0xE6 else 0 else
    if c < 0x1E4EF then if c < 0x1E4EE then 0xE8 else 0xDC else 0xE6 else if c < 0x1E5F0 then if c < 0x1E5EF then if c < 0x1E5EE then 0 else 0xE6 else 0xDC
    else if c == 0x1E6E3 then 0xE6 else 0 else if c < 0x1E8D7 then if c < 0x1E6F5 then if c < 0x1E6EE then if c < 0x1E6E7 then 0xE6 else 0 else if
    c < 0x1E6F0 then 0xE6 else 0 else if c < 0x1E8D0 then if c < 0x1E6F6 then 0xE6 else 0 else 0xDC else if c < 0x1E94B then if c < 0x1E94A then if
    c < 0x1E944 then 0 else 0xE6 else 7 else if c < 0x2FA1E then if c < 0x2F800 then 0 else 0x100 else 0
  }

  // 0: starts anew, and stays as it is in NFC, whatever is before it. 1 to 254: the combining class of a mark. 256: all others.
  opaque function Kind(c: uint32): uint16
  {
    if c < 0x1CE1 then if c < 0xA34 then if c < 0x671 then if c < 0x5AA then if c < 0x35B then KindFrom0000(c) else KindFrom035B(c) else if c < 0x5C5 then
    KindFrom05AA(c) else KindFrom05C5(c) else if c < 0x85C then if c < 0x73F then KindFrom0671(c) else KindFrom073F(c) else if c < 0x93C then KindFrom085C(c)
    else KindFrom093C(c) else if c < 0xF80 then if c < 0xD4D then if c < 0xBBE then KindFrom0A34(c) else KindFrom0BBE(c) else if c < 0xF38 then
    KindFrom0D4D(c) else KindFrom0F38(c) else if c < 0x1A18 then if c < 0x1039 then KindFrom0F80(c) else KindFrom1039(c) else if c < 0x1AEC then
    KindFrom1A18(c) else KindFrom1AEC(c) else if c < 0x10AE5 then if c < 0x302B then if c < 0x1FCC then if c < 0x1DFD then KindFrom1CE1(c) else
    KindFrom1DFD(c) else if c < 0x20E1 then KindFrom1FCC(c) else KindFrom20E1(c) else if c < 0xFA12 then if c < 0xA953 then KindFrom302B(c) else
    KindFromA953(c) else if c < 0xFB42 then KindFromFA12(c) else KindFromFB42(c) else if c < 0x1172B then if c < 0x112EB then if c < 0x11047 then
    KindFrom10AE5(c) else KindFrom11047(c) else if c < 0x11442 then KindFrom112EB(c) else KindFrom11442(c) else if c < 0x1D17B then if c < 0x11D97 then
    KindFrom1172B(c) else KindFrom11D97(c) else if c < 0x1E2AE then KindFrom1D17B(c) else KindFrom1E2AE(c)
  }

  opaque function FirstFrom0000(c: uint32): uint32
  {
    if c < 0xD7 then if c < 0xCC then if c < 0xC7 then if c < 0xC6 then if c < 0xC0 then 0 else 0x41 else 0 else if c < 0xC8 then 0x43 else 0x45 else if
    c < 0xD1 then if c < 0xD0 then 0x49 else 0 else if c < 0xD2 then 0x4E else 0x4F else if c < 0xE0 then if c < 0xDD then if c < 0xD9 then 0 else 0x55 else
    if c < 0xDE then 0x59 else 0 else if c < 0xE7 then if c < 0xE6 then 0x61 else 0 else if c < 0xE8 then 0x63 else 0x65
  }

  opaque function FirstFrom00EC(c: uint32): uint32
  {
    if c < 0x100 then if c < 0xF9 then if c < 0xF2 then if c < 0xF1 then if c < 0xF0 then 0x69 else 0 else 0x6E else if c < 0xF7 then 0x6F else 0 else if
    c < 0xFE then if c < 0xFD then 0x75 else 0x79 else if c < 0xFF then 0 else 0x79 else if c < 0x105 then if c < 0x103 then if c == 0x101 then 0x61 else
    0x41 else if c < 0x104 then 0x61 else 0x41 else if c < 0x107 then if c < 0x106 then 0x61 else 0x43 else if c < 0x108 then 0x63 else 0x43
  }

  opaque function FirstFrom0109(c: uint32): uint32
  {
    if c < 0x113 then if c < 0x10E then if c < 0x10C then if c == 0x10A then 0x43 else 0x63 else if c < 0x10D then 0x43 else 0x63 else if c < 0x110 then if
    c < 0x10F then 0x44 else 0x64 else if c < 0x112 then 0 else 0x45 else if c < 0x117 then if c < 0x115 then if c < 0x114 then 0x65 else 0x45 else if
    c < 0x116 then 0x65 else 0x45 else if c < 0x119 then if c < 0x118 then 0x65 else 0x45 else if c < 0x11A then 0x65 else 0x45
  }

  opaque function FirstFrom011B(c: uint32): uint32
  {
    if c < 0x124 then if c < 0x120 then if c < 0x11E then if c < 0x11D then if c < 0x11C then 0x65 else 0x47 else 0x67 else if c < 0x11F then 0x47 else 0x67
    else if c < 0x122 then if c < 0x121 then 0x47 else 0x67 else if c < 0x123 then 0x47 else 0x67 else if c < 0x12A then if c < 0x128 then if c < 0x126 then
    if c < 0x125 then 0x48 else 0x68 else 0 else if c < 0x129 then 0x49 else 0x69 else if c < 0x12C then if c < 0x12B then 0x49 else 0x69 else if c < 0x12D
    then 0x49 else 0x69
  }

  opaque function FirstFrom012E(c: uint32): uint32
  {
    if c < 0x139 then if c < 0x135 then if c < 0x131 then if c == 0x12F then 0x69 else 0x49 else if c < 0x134 then 0 else 0x4A else if c < 0x137 then if
    c < 0x136 then 0x6A else 0x4B else if c < 0x138 then 0x6B else 0 else if c < 0x13D then if c < 0x13B then if c < 0x13A then 0x4C else 0x6C else if
    c < 0x13C then 0x4C else 0x6C else if c < 0x13F then if c < 0x13E then 0x4C else 0x6C else if c < 0x143 then 0 else 0x4E
  }

  opaque function FirstFrom0144(c: uint32): uint32
  {
    if c < 0x14F then if c < 0x149 then if c < 0x147 then if c == 0x145 then 0x4E else 0x6E else if c < 0x148 then 0x4E else 0x6E else if c < 0x14D then if
    c < 0x14C then 0 else 0x4F else if c < 0x14E then 0x6F else 0x4F else if c < 0x155 then if c < 0x152 then if c == 0x150 then 0x4F else 0x6F else if
    c < 0x154 then 0 else 0x52 else if c < 0x157 then if c < 0x156 then 0x72 else 0x52 else if c < 0x158 then 0x72 else 0x52
  }

  opaque function FirstFrom0159(c: uint32): uint32
  {
    if c < 0x162 then if c < 0x15E then if c < 0x15C then if c < 0x15B then if c < 0x15A then 0x72 else 0x53 else 0x73 else if c < 0x15D then 0x53 else 0x73
    else if c < 0x160 then if c < 0x15F then 0x53 else 0x73 else if c < 0x161 then 0x53 else 0x73 else if c < 0x166 then if c < 0x164 then if c < 0x163 then
    0x54 else 0x74 else if c < 0x165 then 0x54 else 0x74 else if c < 0x169 then if c < 0x168 then 0 else 0x55 else if c < 0x16A then 0x75 else 0x55
  }

  opaque function FirstFrom016B(c: uint32): uint32
  {
    if c < 0x174 then if c < 0x170 then if c < 0x16E then if c == 0x16C then 0x55 else 0x75 else if c < 0x16F then 0x55 else 0x75 else if c < 0x172 then if
    c < 0x171 then 0x55 else 0x75 else if c < 0x173 then 0x55 else 0x75 else if c < 0x179 then if c < 0x177 then if c < 0x176 then if c < 0x175 then 0x57
    else 0x77 else 0x59 else if c < 0x178 then 0x79 else 0x59 else if c < 0x17B then if c < 0x17A then 0x5A else 0x7A else if c < 0x17C then 0x5A else 0x7A
  }

  opaque function FirstFrom017D(c: uint32): uint32
  {
    if c < 0x1CD then if c < 0x1A2 then if c < 0x1A0 then if c < 0x17F then if c < 0x17E then 0x5A else 0x7A else 0 else if c < 0x1A1 then 0x4F else 0x6F
    else if c < 0x1B0 then if c < 0x1AF then 0 else 0x55 else if c < 0x1B1 then 0x75 else 0 else if c < 0x1D1 then if c < 0x1CF then if c < 0x1CE then 0x41
    else 0x61 else if c < 0x1D0 then 0x49 else 0x69 else if c < 0x1D3 then if c < 0x1D2 then 0x4F else 0x6F else if c < 0x1D4 then 0x55 else 0x75
  }

  opaque function FirstFrom01D5(c: uint32): uint32
  {
    if c < 0x1DE then if c < 0x1DA then if c < 0x1D8 then if c == 0x1D6 then 0xFC else 0xDC else if c < 0x1D9 then 0xFC else 0xDC else if c < 0x1DC then if
    c < 0x1DB then 0xFC else 0xDC else if c < 0x1DD then 0xFC else 0 else if c < 0x1E3 then if c < 0x1E1 then if c < 0x1E0 then if c < 0x1DF then 0xC4 else
    0xE4 else 0x226 else if c < 0x1E2 then 0x227 else 0xC6 else if c < 0x1E6 then if c < 0x1E4 then 0xE6 else 0 else if c < 0x1E7 then 0x47 else 0x67
  }

  opaque function FirstFrom01E8(c: uint32): uint32
  {
    if c < 0x1F1 then if c < 0x1ED then if c < 0x1EB then if c < 0x1EA then if c < 0x1E9 then 0x4B else 0x6B else 0x4F else if c < 0x1EC then 0x6F else 0x1EA
    else if c < 0x1EF then if c < 0x1EE then 0x1EB else 0x1B7 else if c < 0x1F0 then 0x292 else 0x6A else if c < 0x1F8 then if c < 0x1F5 then if c < 0x1F4
    then 0 else 0x47 else if c < 0x1F6 then 0x67 else 0 else if c < 0x1FA then if c < 0x1F9 then 0x4E else 0x6E else if c < 0x1FB then 0xC5 else 0xE5
  }

  opaque function FirstFrom01FC(c: uint32): uint32
  {
    if c < 0x205 then if c < 0x201 then if c < 0x1FF then if c < 0x1FE then if c < 0x1FD then 0xC6 else 0xE6 else 0xD8 else if c < 0x200 then 0xF8 else 0x41
    else if c < 0x203 then if c < 0x202 then 0x61 else 0x41 else if c < 0x204 then 0x61 else 0x45 else if c < 0x20A then if c < 0x208 then if c == 0x206 then
    0x45 else 0x65 else if c < 0x209 then 0x49 else 0x69 else if c < 0x20C then if c < 0x20B then 0x49 else 0x69 else if c < 0x20D then 0x4F else 0x6F
  }

  opaque function FirstFrom020E(c: uint32): uint32
  {
    if c < 0x217 then if c < 0x213 then if c < 0x211 then if c < 0x210 then if c < 0x20F then 0x4F else 0x6F else 0x52 else if c < 0x212 then 0x72 else 0x52
    else if c < 0x215 then if c < 0x214 then 0x72 else 0x55 else if c < 0x216 then 0x75 else 0x55 else if c < 0x21B then if c < 0x219 then if c < 0x218 then
    0x75 else 0x53 else if c < 0x21A then 0x73 else 0x54 else if c < 0x21E then if c < 0x21C then 0x74 else 0 else if c < 0x21F then 0x48 else 0x68
  }

  opaque function FirstFrom0220(c: uint32): uint32
  {
    if c < 0x22E then if c < 0x22A then if c < 0x228 then if c < 0x227 then if c < 0x226 then 0 else 0x41 else 0x61 else if c < 0x229 then 0x45 else 0x65
    else if c < 0x22C then if c < 0x22B then 0xD6 else 0xF6 else if c < 0x22D then 0xD5 else 0xF5 else if c < 0x233 then if c < 0x231 then if c < 0x230 then
    if c < 0x22F then 0x4F else 0x6F else 0x22E else if c < 0x232 then 0x22F else 0x59 else if c < 0x340 then if c < 0x234 then 0x79 else 0 else if c < 0x341
    then 0x300 else 0x301
  }

  opaque function FirstFrom0342(c: uint32): uint32
  {
    if c < 0x386 then if c < 0x375 then if c < 0x345 then if c < 0x344 then if c < 0x343 then 0 else 0x313 else 0x308 else if c < 0x374 then 0 else 0x2B9
    else if c < 0x37F then if c < 0x37E then 0 else 0x3B else if c < 0x385 then 0 else 0xA8 else if c < 0x38A then if c < 0x388 then if c < 0x387 then 0x391
    else 0xB7 else if c < 0x389 then 0x395 else 0x397 else if c < 0x38C then if c < 0x38B then 0x399 else 0 else if c < 0x38D then 0x39F else 0
  }

  opaque function FirstFrom038E(c: uint32): uint32
  {
    if c < 0x3AF then if c < 0x3AB then if c < 0x391 then if c < 0x390 then if c < 0x38F then 0x3A5 else 0x3A9 else 0x3CA else if c < 0x3AA then 0 else 0x399
    else if c < 0x3AD then if c < 0x3AC then 0x3A5 else 0x3B1 else if c < 0x3AE then 0x3B5 else 0x3B7 else if c < 0x3CC then if c < 0x3CA then if c < 0x3B1
    then if c < 0x3B0 then 0x3B9 else 0x3CB else 0 else if c < 0x3CB then 0x3B9 else 0x3C5 else if c < 0x3CE then if c < 0x3CD then 0x3BF else 0x3C5 else if
    c < 0x3CF then 0x3C9 else 0
  }

  opaque function FirstFrom03D3(c: uint32): uint32
  {
    if c < 0x40D then if c < 0x404 then if c < 0x402 then if c < 0x400 then if c < 0x3D5 then 0x3D2 else 0 else 0x415 else if c < 0x403 then 0 else 0x413
    else if c < 0x408 then if c < 0x407 then 0 else 0x406 else if c < 0x40C then 0 else 0x41A else if c < 0x41A then if c < 0x40F then if c < 0x40E then
    0x418 else 0x423 else if c < 0x419 then 0 else 0x418 else if c < 0x43A then if c < 0x439 then 0 else 0x438 else if c < 0x450 then 0 else 0x435
  }

  opaque function FirstFrom0452(c: uint32): uint32
  {
    if c < 0x476 then if c < 0x45C then if c < 0x457 then if c == 0x453 then 0x433 else 0 else if c < 0x458 then 0x456 else 0 else if c < 0x45E then if
    c < 0x45D then 0x43A else 0x438 else if c < 0x45F then 0x443 else 0 else if c < 0x4C3 then if c < 0x4C1 then if c < 0x478 then if c < 0x477 then 0x474
    else 0x475 else 0 else if c < 0x4C2 then 0x416 else 0x436 else if c < 0x4D1 then if c < 0x4D0 then 0 else 0x410 else if c < 0x4D2 then 0x430 else 0x410
  }

  opaque function FirstFrom04D3(c: uint32): uint32
  {
    if c < 0x4DE then if c < 0x4DA then if c < 0x4D7 then if c < 0x4D6 then if c < 0x4D4 then 0x430 else 0 else 0x415 else if c < 0x4D8 then 0x435 else 0
    else if c < 0x4DC then if c < 0x4DB then 0x4D8 else 0x4D9 else if c < 0x4DD then 0x416 else 0x436 else if c < 0x4E3 then if c < 0x4E0 then if c < 0x4DF
    then 0x417 else 0x437 else if c < 0x4E2 then 0 else 0x418 else if c < 0x4E5 then if c < 0x4E4 then 0x438 else 0x418 else if c < 0x4E6 then 0x438 else
    0x41E
  }

  opaque function FirstFrom04E7(c: uint32): uint32
  {
    if c < 0x4F1 then if c < 0x4ED then if c < 0x4EB then if c < 0x4EA then if c < 0x4E8 then 0x43E else 0 else 0x4E8 else if c < 0x4EC then 0x4E9 else 0x42D
    else if c < 0x4EF then if c < 0x4EE then 0x44D else 0x423 else if c < 0x4F0 then 0x443 else 0x423 else if c < 0x4F6 then if c < 0x4F4 then if c == 0x4F2
    then 0x423 else 0x443 else if c < 0x4F5 then 0x427 else 0x447 else if c < 0x4F9 then if c < 0x4F8 then 0 else 0x42B else if c < 0x4FA then 0x44B else 0
  }

  opaque function FirstFrom0622(c: uint32): uint32
  {
    if c < 0x6D3 then if c < 0x6C0 then if c < 0x626 then if c == 0x624 then 0x648 else 0x627 else if c < 0x627 then 0x64A else 0 else if c < 0x6C2 then if
    c < 0x6C1 then 0x6D5 else 0 else if c < 0x6C3 then 0x6C1 else 0 else if c < 0x931 then if c < 0x929 then if c < 0x6D4 then 0x6D2 else 0 else if c < 0x92A
    then 0x928 else 0 else if c < 0x934 then if c < 0x932 then 0x930 else 0 else if c < 0x935 then 0x933 else 0
  }

  opaque function FirstFrom0958(c: uint32): uint32
  {
    if c < 0x9CB then if c < 0x95D then if c < 0x95B then if c < 0x95A then if c < 0x959 then 0x915 else 0x916 else 0x917 else if c < 0x95C then 0x91C else
    0x921 else if c < 0x95F then if c < 0x95E then 0x922 else 0x92B else if c < 0x960 then 0x92F else 0 else if c < 0x9DF then if c < 0x9DD then if c < 0x9DC
    then if c < 0x9CD then 0x9C7 else 0 else 0x9A1 else if c < 0x9DE then 0x9A2 else 0 else if c < 0xA33 then if c < 0x9E0 then 0x9AF else 0 else if
    c < 0xA34 then 0xA32 else 0
  }

  opaque function FirstFrom0A36(c: uint32): uint32
  {
    if c < 0xB49 then if c < 0xA5C then if c < 0xA5A then if c < 0xA59 then if c < 0xA37 then 0xA38 else 0 else 0xA16 else if c < 0xA5B then 0xA17 else 0xA1C
    else if c < 0xA5F then if c < 0xA5E then 0 else 0xA2B else if c < 0xB48 then 0 else 0xB47 else if c < 0xB5D then if c < 0xB4D then if c < 0xB4B then 0
    else 0xB47 else if c < 0xB5C then 0 else 0xB21 else if c < 0xB94 then if c < 0xB5E then 0xB22 else 0 else if c < 0xB95 then 0xB92 else 0
  }

  opaque function FirstFrom0BCA(c: uint32): uint32
  {
    if c < 0xCC9 then if c < 0xC49 then if c < 0xBCD then if c == 0xBCB then 0xBC7 else 0xBC6 else if c < 0xC48 then 0 else 0xC46 else if c < 0xCC1 then if
    c < 0xCC0 then 0 else 0xCBF else if c < 0xCC7 then 0 else 0xCC6 else if c < 0xD4B then if c < 0xCCC then if c < 0xCCB then if c < 0xCCA then 0 else 0xCC6
    else 0xCCA else if c < 0xD4A then 0 else 0xD46 else if c < 0xD4D then if c < 0xD4C then 0xD47 else 0xD46 else if c < 0xDDA then 0 else 0xDD9
  }

  opaque function FirstFrom0DDB(c: uint32): uint32
  {
    if c < 0xF52 then if c < 0xF43 then if c < 0xDDE then if c < 0xDDD then if c < 0xDDC then 0 else 0xDD9 else 0xDDC else if c < 0xDDF then 0xDD9 else 0
    else if c < 0xF4D then if c < 0xF44 then 0xF42 else 0 else if c < 0xF4E then 0xF4C else 0 else if c < 0xF5C then if c < 0xF57 then if c < 0xF53 then
    0xF51 else 0 else if c < 0xF58 then 0xF56 else 0 else if c < 0xF69 then if c < 0xF5D then 0xF5B else 0 else if c < 0xF6A then 0xF40 else 0
  }

  opaque function FirstFrom0F73(c: uint32): uint32
  {
    if c < 0xF93 then if c < 0xF78 then if c < 0xF76 then if c == 0xF74 then 0 else 0xF71 else if c < 0xF77 then 0xFB2 else 0 else if c < 0xF81 then if
    c < 0xF79 then 0xFB3 else 0 else if c < 0xF82 then 0xF71 else 0 else if c < 0xFA3 then if c < 0xF9E then if c < 0xF9D then if c < 0xF94 then 0xF92 else 0
    else 0xF9C else if c < 0xFA2 then 0 else 0xFA1 else if c < 0xFA8 then if c < 0xFA7 then 0 else 0xFA6 else if c < 0xFAC then 0 else 0xFAB
  }

  opaque function FirstFrom0FAD(c: uint32): uint32
  {
    if c < 0x1B0A then if c < 0x1B06 then if c < 0x1026 then if c == 0xFB9 then 0xF90 else 0 else if c < 0x1027 then 0x1025 else 0 else if c < 0x1B08 then if
    c < 0x1B07 then 0x1B05 else 0 else if c < 0x1B09 then 0x1B07 else 0 else if c < 0x1B0E then if c < 0x1B0C then if c < 0x1B0B then 0x1B09 else 0 else if
    c < 0x1B0D then 0x1B0B else 0 else if c < 0x1B12 then if c < 0x1B0F then 0x1B0D else 0 else if c < 0x1B13 then 0x1B11 else 0
  }

  opaque function FirstFrom1B3B(c: uint32): uint32
  {
    if c < 0x1E00 then if c < 0x1B41 then if c < 0x1B3E then if c < 0x1B3D then if c < 0x1B3C then 0x1B3A else 0 else 0x1B3C else if c < 0x1B40 then 0 else
    0x1B3E else if c < 0x1B43 then if c < 0x1B42 then 0x1B3F else 0 else if c < 0x1B44 then 0x1B42 else 0 else if c < 0x1E05 then if c < 0x1E03 then if
    c < 0x1E02 then if c < 0x1E01 then 0x41 else 0x61 else 0x42 else if c < 0x1E04 then 0x62 else 0x42 else if c < 0x1E07 then if c < 0x1E06 then 0x62 else
    0x42 else if c < 0x1E08 then 0x62 else 0xC7
  }

  opaque function FirstFrom1E09(c: uint32): uint32
  {
    if c < 0x1E12 then if c < 0x1E0E then if c < 0x1E0C then if c < 0x1E0B then if c < 0x1E0A then 0xE7 else 0x44 else 0x64 else if c < 0x1E0D then 0x44 else
    0x64 else if c < 0x1E10 then if c < 0x1E0F then 0x44 else 0x64 else if c < 0x1E11 then 0x44 else 0x64 else if c < 0x1E16 then if c < 0x1E14 then if
    c < 0x1E13 then 0x44 else 0x64 else if c < 0x1E15 then 0x112 else 0x113 else if c < 0x1E18 then if c < 0x1E17 then 0x112 else 0x113 else if c < 0x1E19
    then 0x45 else 0x65
  }

  opaque function FirstFrom1E1A(c: uint32): uint32
  {
    if c < 0x1E23 then if c < 0x1E1F then if c < 0x1E1D then if c < 0x1E1C then if c < 0x1E1B then 0x45 else 0x65 else 0x228 else if c < 0x1E1E then 0x229
    else 0x46 else if c < 0x1E21 then if c < 0x1E20 then 0x66 else 0x47 else if c < 0x1E22 then 0x67 else 0x48 else if c < 0x1E28 then if c < 0x1E26 then if
    c == 0x1E24 then 0x48 else 0x68 else if c < 0x1E27 then 0x48 else 0x68 else if c < 0x1E2A then if c < 0x1E29 then 0x48 else 0x68 else if c < 0x1E2B then
    0x48 else 0x68
  }

  opaque function FirstFrom1E2C(c: uint32): uint32
  {
    if c < 0x1E35 then if c < 0x1E31 then if c < 0x1E2F then if c < 0x1E2E then if c < 0x1E2D then 0x49 else 0x69 else 0xCF else if c < 0x1E30 then 0xEF else
    0x4B else if c < 0x1E33 then if c < 0x1E32 then 0x6B else 0x4B else if c < 0x1E34 then 0x6B else 0x4B else if c < 0x1E3A then if c < 0x1E38 then if
    c < 0x1E37 then if c < 0x1E36 then 0x6B else 0x4C else 0x6C else if c < 0x1E39 then 0x1E36 else 0x1E37 else if c < 0x1E3C then if c < 0x1E3B then 0x4C
    else 0x6C else if c < 0x1E3D then 0x4C else 0x6C
  }

  opaque function FirstFrom1E3E(c: uint32): uint32
  {
    if c < 0x1E47 then if c < 0x1E43 then if c < 0x1E41 then if c == 0x1E3F then 0x6D else 0x4D else if c < 0x1E42 then 0x6D else 0x4D else if c < 0x1E45
    then if c < 0x1E44 then 0x6D else 0x4E else if c < 0x1E46 then 0x6E else 0x4E else if c < 0x1E4C then if c < 0x1E4A then if c == 0x1E48 then 0x4E else
    0x6E else if c < 0x1E4B then 0x4E else 0x6E else if c < 0x1E4E then if c < 0x1E4D then 0xD5 else 0xF5 else if c < 0x1E4F then 0xD5 else 0xF5
  }

  opaque function FirstFrom1E50(c: uint32): uint32
  {
    if c < 0x1E59 then if c < 0x1E55 then if c < 0x1E53 then if c == 0x1E51 then 0x14D else 0x14C else if c < 0x1E54 then 0x14D else 0x50 else if c < 0x1E57
    then if c < 0x1E56 then 0x70 else 0x50 else if c < 0x1E58 then 0x70 else 0x52 else if c < 0x1E5D then if c < 0x1E5B then if c < 0x1E5A then 0x72 else
    0x52 else if c < 0x1E5C then 0x72 else 0x1E5A else if c < 0x1E5F then if c < 0x1E5E then 0x1E5B else 0x52 else if c < 0x1E60 then 0x72 else 0x53
  }

  opaque function FirstFrom1E61(c: uint32): uint32
  {
    if c < 0x1E6A then if c < 0x1E66 then if c < 0x1E64 then if c == 0x1E62 then 0x53 else 0x73 else if c < 0x1E65 then 0x15A else 0x15B else if c < 0x1E68
    then if c < 0x1E67 then 0x160 else 0x161 else if c < 0x1E69 then 0x1E62 else 0x1E63 else if c < 0x1E6F then if c < 0x1E6D then if c == 0x1E6B then 0x74
    else 0x54 else if c < 0x1E6E then 0x74 else 0x54 else if c < 0x1E71 then if c < 0x1E70 then 0x74 else 0x54 else if c < 0x1E72 then 0x74 else 0x55
  }

  opaque function FirstFrom1E73(c: uint32): uint32
  {
    if c < 0x1E7C then if c < 0x1E78 then if c < 0x1E76 then if c == 0x1E74 then 0x55 else 0x75 else if c < 0x1E77 then 0x55 else 0x75 else if c < 0x1E7A
    then if c < 0x1E79 then 0x168 else 0x169 else if c < 0x1E7B then 0x16A else 0x16B else if c < 0x1E80 then if c < 0x1E7E then if c < 0x1E7D then 0x56 else
    0x76 else if c < 0x1E7F then 0x56 else 0x76 else if c < 0x1E82 then if c < 0x1E81 then 0x57 else 0x77 else if c < 0x1E83 then 0x57 else 0x77
  }

  opaque function FirstFrom1E84(c: uint32): uint32
  {
    if c < 0x1E8D then if c < 0x1E89 then if c < 0x1E87 then if c == 0x1E85 then 0x77 else 0x57 else if c < 0x1E88 then 0x77 else 0x57 else if c < 0x1E8B
    then if c < 0x1E8A then 0x77 else 0x58 else if c < 0x1E8C then 0x78 else 0x58 else if c < 0x1E92 then if c < 0x1E90 then if c < 0x1E8F then if c < 0x1E8E
    then 0x78 else 0x59 else 0x79 else if c < 0x1E91 then 0x5A else 0x7A else if c < 0x1E94 then if c < 0x1E93 then 0x5A else 0x7A else if c < 0x1E95 then
    0x5A else 0x7A
  }

  opaque function FirstFrom1E96(c: uint32): uint32
  {
    if c < 0x1EA2 then if c < 0x1E9B then if c < 0x1E99 then if c < 0x1E98 then if c < 0x1E97 then 0x68 else 0x74 else 0x77 else if c < 0x1E9A then 0x79 else
    0 else if c < 0x1EA0 then if c < 0x1E9C then 0x17F else 0 else if c < 0x1EA1 then 0x41 else 0x61 else if c < 0x1EA6 then if c < 0x1EA4 then if c < 0x1EA3
    then 0x41 else 0x61 else if c < 0x1EA5 then 0xC2 else 0xE2 else if c < 0x1EA8 then if c < 0x1EA7 then 0xC2 else 0xE2 else if c < 0x1EA9 then 0xC2 else
    0xE2
  }

  opaque function FirstFrom1EAA(c: uint32): uint32
  {
    if c < 0x1EB3 then if c < 0x1EAF then if c < 0x1EAD then if c < 0x1EAC then if c < 0x1EAB then 0xC2 else 0xE2 else 0x1EA0 else if c < 0x1EAE then 0x1EA1
    else 0x102 else if c < 0x1EB1 then if c < 0x1EB0 then 0x103 else 0x102 else if c < 0x1EB2 then 0x103 else 0x102 else if c < 0x1EB8 then if c < 0x1EB6
    then if c == 0x1EB4 then 0x102 else 0x103 else if c < 0x1EB7 then 0x1EA0 else 0x1EA1 else if c < 0x1EBA then if c < 0x1EB9 then 0x45 else 0x65 else if
    c < 0x1EBB then 0x45 else 0x65
  }

  opaque function FirstFrom1EBC(c: uint32): uint32
  {
    if c < 0x1EC5 then if c < 0x1EC1 then if c < 0x1EBF then if c < 0x1EBE then if c < 0x1EBD then 0x45 else 0x65 else 0xCA else if c < 0x1EC0 then 0xEA else
    0xCA else if c < 0x1EC3 then if c < 0x1EC2 then 0xEA else 0xCA else if c < 0x1EC4 then 0xEA else 0xCA else if c < 0x1EC9 then if c < 0x1EC7 then if
    c < 0x1EC6 then 0xEA else 0x1EB8 else if c < 0x1EC8 then 0x1EB9 else 0x49 else if c < 0x1ECB then if c < 0x1ECA then 0x69 else 0x49 else if c < 0x1ECC
    then 0x69 else 0x4F
  }

  opaque function FirstFrom1ECD(c: uint32): uint32
  {
    if c < 0x1ED6 then if c < 0x1ED2 then if c < 0x1ED0 then if c == 0x1ECE then 0x4F else 0x6F else if c < 0x1ED1 then 0xD4 else 0xF4 else if c < 0x1ED4
    then if c < 0x1ED3 then 0xD4 else 0xF4 else if c < 0x1ED5 then 0xD4 else 0xF4 else if c < 0x1EDB then if c < 0x1ED9 then if c < 0x1ED8 then if c < 0x1ED7
    then 0xD4 else 0xF4 else 0x1ECC else if c < 0x1EDA then 0x1ECD else 0x1A0 else if c < 0x1EDD then if c < 0x1EDC then 0x1A1 else 0x1A0 else if c < 0x1EDE
    then 0x1A1 else 0x1A0
  }

  opaque function FirstFrom1EDF(c: uint32): uint32
  {
    if c < 0x1EE8 then if c < 0x1EE4 then if c < 0x1EE2 then if c == 0x1EE0 then 0x1A0 else 0x1A1 else if c < 0x1EE3 then 0x1A0 else 0x1A1 else if c < 0x1EE6
    then if c < 0x1EE5 then 0x55 else 0x75 else if c < 0x1EE7 then 0x55 else 0x75 else if c < 0x1EEC then if c < 0x1EEA then if c < 0x1EE9 then 0x1AF else
    0x1B0 else if c < 0x1EEB then 0x1AF else 0x1B0 else if c < 0x1EEE then if c < 0x1EED then 0x1AF else 0x1B0 else if c < 0x1EEF then 0x1AF else 0x1B0
  }

  opaque function FirstFrom1EF0(c: uint32): uint32
  {
    if c < 0x1EF9 then if c < 0x1EF5 then if c < 0x1EF3 then if c < 0x1EF2 then if c < 0x1EF1 then 0x1AF else 0x1B0 else 0x59 else if c < 0x1EF4 then 0x79
    else 0x59 else if c < 0x1EF7 then if c < 0x1EF6 then 0x79 else 0x59 else if c < 0x1EF8 then 0x79 else 0x59 else if c < 0x1F04 then if c < 0x1F02 then if
    c < 0x1F00 then if c < 0x1EFA then 0x79 else 0 else 0x3B1 else if c < 0x1F03 then 0x1F00 else 0x1F01 else if c < 0x1F06 then if c < 0x1F05 then 0x1F00
    else 0x1F01 else if c < 0x1F07 then 0x1F00 else 0x1F01
  }

  opaque function FirstFrom1F08(c: uint32): uint32
  {
    if c < 0x1F13 then if c < 0x1F0E then if c < 0x1F0C then if c < 0x1F0B then if c < 0x1F0A then 0x391 else 0x1F08 else 0x1F09 else if c < 0x1F0D then
    0x1F08 else 0x1F09 else if c < 0x1F10 then if c < 0x1F0F then 0x1F08 else 0x1F09 else if c < 0x1F12 then 0x3B5 else 0x1F10 else if c < 0x1F18 then if
    c < 0x1F15 then if c < 0x1F14 then 0x1F11 else 0x1F10 else if c < 0x1F16 then 0x1F11 else 0 else if c < 0x1F1B then if c < 0x1F1A then 0x395 else 0x1F18
    else if c < 0x1F1C then 0x1F19 else 0x1F18
  }

  opaque function FirstFrom1F1D(c: uint32): uint32
  {
    if c < 0x1F28 then if c < 0x1F24 then if c < 0x1F22 then if c < 0x1F20 then if c < 0x1F1E then 0x1F19 else 0 else 0x3B7 else if c < 0x1F23 then 0x1F20
    else 0x1F21 else if c < 0x1F26 then if c < 0x1F25 then 0x1F20 else 0x1F21 else if c < 0x1F27 then 0x1F20 else 0x1F21 else if c < 0x1F2E then if
    c < 0x1F2C then if c < 0x1F2B then if c < 0x1F2A then 0x397 else 0x1F28 else 0x1F29 else if c < 0x1F2D then 0x1F28 else 0x1F29 else if c < 0x1F30 then if
    c < 0x1F2F then 0x1F28 else 0x1F29 else if c < 0x1F32 then 0x3B9 else 0x1F30
  }

  opaque function FirstFrom1F33(c: uint32): uint32
  {
    if c < 0x1F3D then if c < 0x1F38 then if c < 0x1F36 then if c == 0x1F34 then 0x1F30 else 0x1F31 else if c < 0x1F37 then 0x1F30 else 0x1F31 else if
    c < 0x1F3B then if c < 0x1F3A then 0x399 else 0x1F38 else if c < 0x1F3C then 0x1F39 else 0x1F38 else if c < 0x1F42 then if c < 0x1F3F then if c < 0x1F3E
    then 0x1F39 else 0x1F38 else if c < 0x1F40 then 0x1F39 else 0x3BF else if c < 0x1F44 then if c < 0x1F43 then 0x1F40 else 0x1F41 else if c < 0x1F45 then
    0x1F40 else 0x1F41
  }

  opaque function FirstFrom1F46(c: uint32): uint32
  {
    if c < 0x1F53 then if c < 0x1F4D then if c < 0x1F4B then if c < 0x1F4A then if c < 0x1F48 then 0 else 0x39F else 0x1F48 else if c < 0x1F4C then 0x1F49
    else 0x1F48 else if c < 0x1F50 then if c < 0x1F4E then 0x1F49 else 0 else if c < 0x1F52 then 0x3C5 else 0x1F50 else if c < 0x1F58 then if c < 0x1F56 then
    if c == 0x1F54 then 0x1F50 else 0x1F51 else if c < 0x1F57 then 0x1F50 else 0x1F51 else if c < 0x1F5A then if c < 0x1F59 then 0 else 0x3A5 else if
    c < 0x1F5B then 0 else 0x1F59
  }

  opaque function FirstFrom1F5C(c: uint32): uint32
  {
    if c < 0x1F66 then if c < 0x1F62 then if c < 0x1F5F then if c == 0x1F5D then 0x1F59 else 0 else if c < 0x1F60 then 0x1F59 else 0x3C9 else if c < 0x1F64
    then if c < 0x1F63 then 0x1F60 else 0x1F61 else if c < 0x1F65 then 0x1F60 else 0x1F61 else if c < 0x1F6B then if c < 0x1F68 then if c < 0x1F67 then
    0x1F60 else 0x1F61 else if c < 0x1F6A then 0x3A9 else 0x1F68 else if c < 0x1F6D then if c < 0x1F6C then 0x1F69 else 0x1F68 else if c < 0x1F6E then 0x1F69
    else 0x1F68
  }

  opaque function FirstFrom1F6F(c: uint32): uint32
  {
    if c < 0x1F78 then if c < 0x1F74 then if c < 0x1F72 then if c < 0x1F71 then if c < 0x1F70 then 0x1F69 else 0x3B1 else 0x3AC else if c < 0x1F73 then 0x3B5
    else 0x3AD else if c < 0x1F76 then if c < 0x1F75 then 0x3B7 else 0x3AE else if c < 0x1F77 then 0x3B9 else 0x3AF else if c < 0x1F7D then if c < 0x1F7B
    then if c < 0x1F7A then if c < 0x1F79 then 0x3BF else 0x3CC else 0x3C5 else if c < 0x1F7C then 0x3CD else 0x3C9 else if c < 0x1F80 then if c < 0x1F7E
    then 0x3CE else 0 else if c < 0x1F81 then 0x1F00 else 0x1F01
  }

  opaque function FirstFrom1F82(c: uint32): uint32
  {
    if c < 0x1F8B then if c < 0x1F87 then if c < 0x1F85 then if c < 0x1F84 then if c < 0x1F83 then 0x1F02 else 0x1F03 else 0x1F04 else if c < 0x1F86 then
    0x1F05 else 0x1F06 else if c < 0x1F89 then if c < 0x1F88 then 0x1F07 else 0x1F08 else if c < 0x1F8A then 0x1F09 else 0x1F0A else if c < 0x1F8F then if
    c < 0x1F8D then if c < 0x1F8C then 0x1F0B else 0x1F0C else if c < 0x1F8E then 0x1F0D else 0x1F0E else if c < 0x1F91 then if c < 0x1F90 then 0x1F0F else
    0x1F20 else if c < 0x1F92 then 0x1F21 else 0x1F22
  }

  opaque function FirstFrom1F93(c: uint32): uint32
  {
    if c < 0x1F9C then if c < 0x1F98 then if c < 0x1F96 then if c < 0x1F95 then if c < 0x1F94 then 0x1F23 else 0x1F24 else 0x1F25 else if c < 0x1F97 then
    0x1F26 else 0x1F27 else if c < 0x1F9A then if c < 0x1F99 then 0x1F28 else 0x1F29 else if c < 0x1F9B then 0x1F2A else 0x1F2B else if c < 0x1FA1 then if
    c < 0x1F9F then if c < 0x1F9E then if c < 0x1F9D then 0x1F2C else 0x1F2D else 0x1F2E else if c < 0x1FA0 then 0x1F2F else 0x1F60 else if c < 0x1FA3 then
    if c < 0x1FA2 then 0x1F61 else 0x1F62 else if c < 0x1FA4 then 0x1F63 else 0x1F64
  }

  opaque function FirstFrom1FA5(c: uint32): uint32
  {
    if c < 0x1FAE then if c < 0x1FAA then if c < 0x1FA8 then if c < 0x1FA7 then if c < 0x1FA6 then 0x1F65 else 0x1F66 else 0x1F67 else if c < 0x1FA9 then
    0x1F68 else 0x1F69 else if c < 0x1FAC then if c < 0x1FAB then 0x1F6A else 0x1F6B else if c < 0x1FAD then 0x1F6C else 0x1F6D else if c < 0x1FB3 then if
    c < 0x1FB0 then if c < 0x1FAF then 0x1F6E else 0x1F6F else if c < 0x1FB2 then 0x3B1 else 0x1F70 else if c < 0x1FB5 then if c < 0x1FB4 then 0x3B1 else
    0x3AC else if c < 0x1FB6 then 0 else 0x3B1
  }

  opaque function FirstFrom1FB7(c: uint32): uint32
  {
    if c < 0x1FC3 then if c < 0x1FBE then if c < 0x1FBC then if c < 0x1FBB then if c < 0x1FB8 then 0x1FB6 else 0x391 else 0x386 else if c < 0x1FBD then 0x391
    else 0 else if c < 0x1FC1 then if c < 0x1FBF then 0x3B9 else 0 else if c < 0x1FC2 then 0xA8 else 0x1F74 else if c < 0x1FC8 then if c < 0x1FC6 then if
    c < 0x1FC5 then if c < 0x1FC4 then 0x3B7 else 0x3AE else 0 else if c < 0x1FC7 then 0x3B7 else 0x1FC6 else if c < 0x1FCA then if c < 0x1FC9 then 0x395
    else 0x388 else if c < 0x1FCB then 0x397 else 0x389
  }

  opaque function FirstFrom1FCC(c: uint32): uint32
  {
    if c < 0x1FDB then if c < 0x1FD4 then if c < 0x1FD2 then if c < 0x1FD0 then if c < 0x1FCD then 0x397 else 0x1FBF else 0x3B9 else if c < 0x1FD3 then 0x3CA
    else 0x390 else if c < 0x1FD7 then if c < 0x1FD6 then 0 else 0x3B9 else if c < 0x1FD8 then 0x3CA else 0x399 else if c < 0x1FE2 then if c < 0x1FDD then if
    c < 0x1FDC then 0x38A else 0 else if c < 0x1FE0 then 0x1FFE else 0x3C5 else if c < 0x1FE4 then if c < 0x1FE3 then 0x3CB else 0x3B0 else if c < 0x1FE6
    then 0x3C1 else 0x3C5
  }

  opaque function FirstFrom1FE7(c: uint32): uint32
  {
    if c < 0x1FF3 then if c < 0x1FEE then if c < 0x1FEC then if c < 0x1FEB then if c < 0x1FE8 then 0x3CB else 0x3A5 else 0x38E else if c < 0x1FED then 0x3A1
    else 0xA8 else if c < 0x1FF0 then if c < 0x1FEF then 0x385 else 0x60 else if c < 0x1FF2 then 0 else 0x1F7C else if c < 0x1FF8 then if c < 0x1FF6 then if
    c < 0x1FF5 then if c < 0x1FF4 then 0x3C9 else 0x3CE else 0 else if c < 0x1FF7 then 0x3C9 else 0x1FF6 else if c < 0x1FFA then if c < 0x1FF9 then 0x39F
    else 0x38C else if c < 0x1FFB then 0x3A9 else 0x38F
  }

  opaque function FirstFrom1FFC(c: uint32): uint32
  {
    if c < 0x212B then if c < 0x2002 then if c < 0x2000 then if c < 0x1FFE then if c < 0x1FFD then 0x3A9 else 0xB4 else 0 else if c < 0x2001 then 0x2002 else
    0x2003 else if c < 0x2127 then if c < 0x2126 then 0 else 0x3A9 else if c < 0x212A then 0 else 0x4B else if c < 0x219C then if c < 0x219A then if
    c < 0x212C then 0xC5 else 0 else if c < 0x219B then 0x2190 else 0x2192 else if c < 0x21AF then if c < 0x21AE then 0 else 0x2194 else if c < 0x21CD then 0
    else 0x21D0
  }

  opaque function FirstFrom21CE(c: uint32): uint32
  {
    if c < 0x2224 then if c < 0x2209 then if c < 0x2204 then if c < 0x21D0 then if c < 0x21CF then 0x21D4 else 0x21D2 else 0 else if c < 0x2205 then 0x2203
    else 0 else if c < 0x220C then if c < 0x220A then 0x2208 else 0 else if c < 0x220D then 0x220B else 0 else if c < 0x2242 then if c < 0x2227 then if
    c < 0x2226 then if c < 0x2225 then 0x2223 else 0 else 0x2225 else if c < 0x2241 then 0 else 0x223C else if c < 0x2245 then if c < 0x2244 then 0 else
    0x2243 else if c < 0x2247 then 0 else 0x2245
  }

  opaque function FirstFrom2248(c: uint32): uint32
  {
    if c < 0x226F then if c < 0x2262 then if c < 0x2260 then if c == 0x2249 then 0x2248 else 0 else if c < 0x2261 then 0x3D else 0 else if c < 0x226D then if
    c < 0x2263 then 0x2261 else 0 else if c < 0x226E then 0x224D else 0x3C else if c < 0x2274 then if c < 0x2271 then if c < 0x2270 then 0x3E else 0x2264
    else if c < 0x2272 then 0x2265 else 0 else if c < 0x2276 then if c < 0x2275 then 0x2272 else 0x2273 else if c < 0x2278 then 0 else 0x2276
  }

  opaque function FirstFrom2279(c: uint32): uint32
  {
    if c < 0x2289 then if c < 0x2284 then if c < 0x2281 then if c < 0x2280 then if c < 0x227A then 0x2277 else 0 else 0x227A else if c < 0x2282 then 0x227B
    else 0 else if c < 0x2286 then if c < 0x2285 then 0x2282 else 0x2283 else if c < 0x2288 then 0 else 0x2286 else if c < 0x22AF then if c < 0x22AD then if
    c < 0x22AC then if c < 0x228A then 0x2287 else 0 else 0x22A2 else if c < 0x22AE then 0x22A8 else 0x22A9 else if c < 0x22E0 then if c < 0x22B0 then 0x22AB
    else 0 else if c < 0x22E1 then 0x227C else 0x227D
  }

  opaque function FirstFrom22E2(c: uint32): uint32
  {
    if c < 0x232A then if c < 0x22EC then if c < 0x22EA then if c < 0x22E4 then if c < 0x22E3 then 0x2291 else 0x2292 else 0 else if c < 0x22EB then 0x22B2
    else 0x22B3 else if c < 0x22EE then if c < 0x22ED then 0x22B4 else 0x22B5 else if c < 0x2329 then 0 else 0x3008 else if c < 0x304C then if c < 0x2ADC
    then if c < 0x232B then 0x3009 else 0 else if c < 0x2ADD then 0x2ADD else 0 else if c < 0x304E then if c < 0x304D then 0x304B else 0 else if c < 0x304F
    then 0x304D else 0
  }

  opaque function FirstFrom3050(c: uint32): uint32
  {
    if c < 0x3059 then if c < 0x3055 then if c < 0x3053 then if c < 0x3052 then if c < 0x3051 then 0x304F else 0 else 0x3051 else if c < 0x3054 then 0 else
    0x3053 else if c < 0x3057 then if c < 0x3056 then 0 else 0x3055 else if c < 0x3058 then 0 else 0x3057 else if c < 0x305E then if c < 0x305C then if
    c == 0x305A then 0x3059 else 0 else if c < 0x305D then 0x305B else 0 else if c < 0x3060 then if c < 0x305F then 0x305D else 0 else if c < 0x3061 then
    0x305F else 0
  }

  opaque function FirstFrom3062(c: uint32): uint32
  {
    if c < 0x3072 then if c < 0x3068 then if c < 0x3066 then if c < 0x3065 then if c < 0x3063 then 0x3061 else 0 else 0x3064 else if c < 0x3067 then 0 else
    0x3066 else if c < 0x306A then if c < 0x3069 then 0 else 0x3068 else if c < 0x3070 then 0 else 0x306F else if c < 0x3078 then if c < 0x3075 then if
    c < 0x3073 then 0 else 0x3072 else if c < 0x3076 then 0 else 0x3075 else if c < 0x307B then if c < 0x3079 then 0 else 0x3078 else if c < 0x307C then 0
    else 0x307B
  }

  opaque function FirstFrom307E(c: uint32): uint32
  {
    if c < 0x30B0 then if c < 0x30AC then if c < 0x309E then if c == 0x3094 then 0x3046 else 0 else if c < 0x309F then 0x309D else 0 else if c < 0x30AE then
    if c < 0x30AD then 0x30AB else 0 else if c < 0x30AF then 0x30AD else 0 else if c < 0x30B5 then if c < 0x30B3 then if c < 0x30B2 then if c < 0x30B1 then
    0x30AF else 0 else 0x30B1 else if c < 0x30B4 then 0 else 0x30B3 else if c < 0x30B7 then if c < 0x30B6 then 0 else 0x30B5 else if c < 0x30B8 then 0 else
    0x30B7
  }

  opaque function FirstFrom30B9(c: uint32): uint32
  {
    if c < 0x30C2 then if c < 0x30BE then if c < 0x30BC then if c == 0x30BA then 0x30B9 else 0 else if c < 0x30BD then 0x30BB else 0 else if c < 0x30C0 then
    if c < 0x30BF then 0x30BD else 0 else if c < 0x30C1 then 0x30BF else 0 else if c < 0x30C8 then if c < 0x30C6 then if c < 0x30C5 then if c < 0x30C3 then
    0x30C1 else 0 else 0x30C4 else if c < 0x30C7 then 0 else 0x30C6 else if c < 0x30CA then if c < 0x30C9 then 0 else 0x30C8 else if c < 0x30D0 then 0 else
    0x30CF
  }

  opaque function FirstFrom30D2(c: uint32): uint32
  {
    if c < 0x30F4 then if c < 0x30D9 then if c < 0x30D6 then if c < 0x30D5 then if c < 0x30D3 then 0 else 0x30D2 else 0 else if c < 0x30D8 then 0x30D5 else 0
    else if c < 0x30DC then if c < 0x30DB then 0x30D8 else 0 else if c < 0x30DE then 0x30DB else 0 else if c < 0x30FA then if c < 0x30F8 then if c < 0x30F7
    then if c < 0x30F5 then 0x30A6 else 0 else 0x30EF else if c < 0x30F9 then 0x30F0 else 0x30F1 else if c < 0x30FE then if c < 0x30FB then 0x30F2 else 0
    else if c < 0x30FF then 0x30FD else 0
  }

  opaque function FirstFromF900(c: uint32): uint32
  {
    if c < 0xF910 then if c < 0xF909 then if c < 0xF904 then if c < 0xF902 then if c < 0xF901 then 0x8C48 else 0x66F4 else if c < 0xF903 then 0x8ECA else
    0x8CC8 else if c < 0xF906 then if c < 0xF905 then 0x6ED1 else 0x4E32 else if c < 0xF907 then 0x53E5 else 0x9F9C else if c < 0xF90D then if c < 0xF90B
    then if c < 0xF90A then 0x5951 else 0x91D1 else if c < 0xF90C then 0x5587 else 0x5948 else if c < 0xF90F then if c < 0xF90E then 0x61F6 else 0x7669 else
    0x7F85 else if c < 0xF917 then if c < 0xF914 then if c < 0xF912 then if c < 0xF911 then 0x863F else 0x87BA else if c < 0xF913 then 0x88F8 else 0x908F
    else if c < 0xF916 then if c < 0xF915 then 0x6A02 else 0x6D1B else 0x70D9 else if c < 0xF91B then if c < 0xF919 then if c < 0xF918 then 0x73DE else
    0x843D else if c < 0xF91A then 0x916A else 0x99F1 else if c < 0xF91D then if c < 0xF91C then 0x4E82 else 0x5375 else 0x6B04
  }

  opaque function FirstFromF91E(c: uint32): uint32
  {
    if c < 0xF92D then if c < 0xF926 then if c < 0xF922 then if c < 0xF920 then if c < 0xF91F then 0x721B else 0x862D else if c < 0xF921 then 0x9E1E else
    0x5D50 else if c < 0xF924 then if c < 0xF923 then 0x6FEB else 0x85CD else if c < 0xF925 then 0x8964 else 0x62C9 else if c < 0xF92A then if c < 0xF928
    then if c < 0xF927 then 0x81D8 else 0x881F else if c < 0xF929 then 0x5ECA else 0x6717 else if c < 0xF92C then if c < 0xF92B then 0x6D6A else 0x72FC else
    0x90CE else if c < 0xF934 then if c < 0xF931 then if c < 0xF92F then if c < 0xF92E then 0x4F86 else 0x51B7 else if c < 0xF930 then 0x52DE else 0x64C4
    else if c < 0xF933 then if c < 0xF932 then 0x6AD3 else 0x7210 else 0x76E7 else if c < 0xF938 then if c < 0xF936 then if c < 0xF935 then 0x8001 else
    0x8606 else if c < 0xF937 then 0x865C else 0x8DEF else if c < 0xF93A then if c < 0xF939 then 0x9732 else 0x9B6F else 0x9DFA
  }

  opaque function FirstFromF93B(c: uint32): uint32
  {
    if c < 0xF94A then if c < 0xF943 then if c < 0xF93F then if c < 0xF93D then if c < 0xF93C then 0x788C else 0x797F else if c < 0xF93E then 0x7DA0 else
    0x83C9 else if c < 0xF941 then if c < 0xF940 then 0x9304 else 0x9E7F else if c < 0xF942 then 0x8AD6 else 0x58DF else if c < 0xF947 then if c < 0xF945
    then if c < 0xF944 then 0x5F04 else 0x7C60 else if c < 0xF946 then 0x807E else 0x7262 else if c < 0xF949 then if c < 0xF948 then 0x78CA else 0x8CC2 else
    0x96F7 else if c < 0xF951 then if c < 0xF94E then if c < 0xF94C then if c < 0xF94B then 0x58D8 else 0x5C62 else if c < 0xF94D then 0x6A13 else 0x6DDA
    else if c < 0xF950 then if c < 0xF94F then 0x6F0F else 0x7D2F else 0x7E37 else if c < 0xF955 then if c < 0xF953 then if c < 0xF952 then 0x964B else
    0x52D2 else if c < 0xF954 then 0x808B else 0x51DC else if c < 0xF957 then if c < 0xF956 then 0x51CC else 0x7A1C else 0x7DBE
  }

  opaque function FirstFromF958(c: uint32): uint32
  {
    if c < 0xF967 then if c < 0xF960 then if c < 0xF95C then if c < 0xF95A then if c < 0xF959 then 0x83F1 else 0x9675 else if c < 0xF95B then 0x8B80 else
    0x62CF else if c < 0xF95E then if c < 0xF95D then 0x6A02 else 0x8AFE else if c < 0xF95F then 0x4E39 else 0x5BE7 else if c < 0xF964 then if c < 0xF962
    then if c < 0xF961 then 0x6012 else 0x7387 else if c < 0xF963 then 0x7570 else 0x5317 else if c < 0xF966 then if c < 0xF965 then 0x78FB else 0x4FBF else
    0x5FA9 else if c < 0xF96E then if c < 0xF96B then if c < 0xF969 then if c < 0xF968 then 0x4E0D else 0x6CCC else if c < 0xF96A then 0x6578 else 0x7D22
    else if c < 0xF96D then if c < 0xF96C then 0x53C3 else 0x585E else 0x7701 else if c < 0xF972 then if c < 0xF970 then if c < 0xF96F then 0x8449 else
    0x8AAA else if c < 0xF971 then 0x6BBA else 0x8FB0 else if c < 0xF974 then if c < 0xF973 then 0x6C88 else 0x62FE else 0x82E5
  }

  opaque function FirstFromF975(c: uint32): uint32
  {
    if c < 0xF984 then if c < 0xF97D then if c < 0xF979 then if c < 0xF977 then if c < 0xF976 then 0x63A0 else 0x7565 else if c < 0xF978 then 0x4EAE else
    0x5169 else if c < 0xF97B then if c < 0xF97A then 0x51C9 else 0x6881 else if c < 0xF97C then 0x7CE7 else 0x826F else if c < 0xF981 then if c < 0xF97F
    then if c < 0xF97E then 0x8AD2 else 0x91CF else if c < 0xF980 then 0x52F5 else 0x5442 else if c < 0xF983 then if c < 0xF982 then 0x5973 else 0x5EEC else
    0x65C5 else if c < 0xF98B then if c < 0xF988 then if c < 0xF986 then if c < 0xF985 then 0x6FFE else 0x792A else if c < 0xF987 then 0x95AD else 0x9A6A
    else if c < 0xF98A then if c < 0xF989 then 0x9E97 else 0x9ECE else 0x529B else if c < 0xF98F then if c < 0xF98D then if c < 0xF98C then 0x66C6 else
    0x6B77 else if c < 0xF98E then 0x8F62 else 0x5E74 else if c < 0xF991 then if c < 0xF990 then 0x6190 else 0x6200 else 0x649A
  }

  opaque function FirstFromF992(c: uint32): uint32
  {
    if c < 0xF9A1 then if c < 0xF99A then if c < 0xF996 then if c < 0xF994 then if c < 0xF993 then 0x6F23 else 0x7149 else if c < 0xF995 then 0x7489 else
    0x79CA else if c < 0xF998 then if c < 0xF997 then 0x7DF4 else 0x806F else if c < 0xF999 then 0x8F26 else 0x84EE else if c < 0xF99E then if c < 0xF99C
    then if c < 0xF99B then 0x9023 else 0x934A else if c < 0xF99D then 0x5217 else 0x52A3 else if c < 0xF9A0 then if c < 0xF99F then 0x54BD else 0x70C8 else
    0x88C2 else if c < 0xF9A8 then if c < 0xF9A5 then if c < 0xF9A3 then if c < 0xF9A2 then 0x8AAA else 0x5EC9 else if c < 0xF9A4 then 0x5FF5 else 0x637B
    else if c < 0xF9A7 then if c < 0xF9A6 then 0x6BAE else 0x7C3E else 0x7375 else if c < 0xF9AC then if c < 0xF9AA then if c < 0xF9A9 then 0x4EE4 else
    0x56F9 else if c < 0xF9AB then 0x5BE7 else 0x5DBA else if c < 0xF9AE then if c < 0xF9AD then 0x601C else 0x73B2 else 0x7469
  }

  opaque function FirstFromF9AF(c: uint32): uint32
  {
    if c < 0xF9BE then if c < 0xF9B7 then if c < 0xF9B3 then if c < 0xF9B1 then if c < 0xF9B0 then 0x7F9A else 0x8046 else if c < 0xF9B2 then 0x9234 else
    0x96F6 else if c < 0xF9B5 then if c < 0xF9B4 then 0x9748 else 0x9818 else if c < 0xF9B6 then 0x4F8B else 0x79AE else if c < 0xF9BB then if c < 0xF9B9
    then if c < 0xF9B8 then 0x91B4 else 0x96B8 else if c < 0xF9BA then 0x60E1 else 0x4E86 else if c < 0xF9BD then if c < 0xF9BC then 0x50DA else 0x5BEE else
    0x5C3F else if c < 0xF9C5 then if c < 0xF9C2 then if c < 0xF9C0 then if c < 0xF9BF then 0x6599 else 0x6A02 else if c < 0xF9C1 then 0x71CE else 0x7642
    else if c < 0xF9C4 then if c < 0xF9C3 then 0x84FC else 0x907C else 0x9F8D else if c < 0xF9C9 then if c < 0xF9C7 then if c < 0xF9C6 then 0x6688 else
    0x962E else if c < 0xF9C8 then 0x5289 else 0x677B else if c < 0xF9CB then if c < 0xF9CA then 0x67F3 else 0x6D41 else 0x6E9C
  }

  opaque function FirstFromF9CC(c: uint32): uint32
  {
    if c < 0xF9DB then if c < 0xF9D4 then if c < 0xF9D0 then if c < 0xF9CE then if c < 0xF9CD then 0x7409 else 0x7559 else if c < 0xF9CF then 0x786B else
    0x7D10 else if c < 0xF9D2 then if c < 0xF9D1 then 0x985E else 0x516D else if c < 0xF9D3 then 0x622E else 0x9678 else if c < 0xF9D8 then if c < 0xF9D6
    then if c < 0xF9D5 then 0x502B else 0x5D19 else if c < 0xF9D7 then 0x6DEA else 0x8F2A else if c < 0xF9DA then if c < 0xF9D9 then 0x5F8B else 0x6144 else
    0x6817 else if c < 0xF9E3 then if c < 0xF9DF then if c < 0xF9DD then if c < 0xF9DC then 0x7387 else 0x9686 else if c < 0xF9DE then 0x5229 else 0x540F
    else if c < 0xF9E1 then if c < 0xF9E0 then 0x5C65 else 0x6613 else if c < 0xF9E2 then 0x674E else 0x68A8 else if c < 0xF9E7 then if c < 0xF9E5 then if
    c < 0xF9E4 then 0x6CE5 else 0x7406 else if c < 0xF9E6 then 0x75E2 else 0x7F79 else if c < 0xF9E9 then if c < 0xF9E8 then 0x88CF else 0x88E1 else 0x91CC
  }

  opaque function FirstFromF9EA(c: uint32): uint32
  {
    if c < 0xF9F9 then if c < 0xF9F2 then if c < 0xF9EE then if c < 0xF9EC then if c < 0xF9EB then 0x96E2 else 0x533F else if c < 0xF9ED then 0x6EBA else
    0x541D else if c < 0xF9F0 then if c < 0xF9EF then 0x71D0 else 0x7498 else if c < 0xF9F1 then 0x85FA else 0x96A3 else if c < 0xF9F6 then if c < 0xF9F4
    then if c < 0xF9F3 then 0x9C57 else 0x9E9F else if c < 0xF9F5 then 0x6797 else 0x6DCB else if c < 0xF9F8 then if c < 0xF9F7 then 0x81E8 else 0x7ACB else
    0x7B20 else if c < 0xFA00 then if c < 0xF9FD then if c < 0xF9FB then if c < 0xF9FA then 0x7C92 else 0x72C0 else if c < 0xF9FC then 0x7099 else 0x8B58
    else if c < 0xF9FF then if c < 0xF9FE then 0x4EC0 else 0x8336 else 0x523A else if c < 0xFA04 then if c < 0xFA02 then if c < 0xFA01 then 0x5207 else
    0x5EA6 else if c < 0xFA03 then 0x62D3 else 0x7CD6 else if c < 0xFA06 then if c < 0xFA05 then 0x5B85 else 0x6D1E else 0x66B4
  }

  opaque function FirstFromFA07(c: uint32): uint32
  {
    if c < 0xFA18 then if c < 0xFA10 then if c < 0xFA0B then if c < 0xFA09 then if c < 0xFA08 then 0x8F3B else 0x884C else if c < 0xFA0A then 0x964D else
    0x898B else if c < 0xFA0D then if c < 0xFA0C then 0x5ED3 else 0x5140 else if c < 0xFA0E then 0x55C0 else 0 else if c < 0xFA15 then if c < 0xFA12 then if
    c < 0xFA11 then 0x585A else 0 else if c < 0xFA13 then 0x6674 else 0 else if c < 0xFA17 then if c < 0xFA16 then 0x51DE else 0x732A else 0x76CA else if
    c < 0xFA1F then if c < 0xFA1C then if c < 0xFA1A then if c < 0xFA19 then 0x793C else 0x795E else if c < 0xFA1B then 0x7965 else 0x798F else if c < 0xFA1E
    then if c < 0xFA1D then 0x9756 else 0x7CBE else 0x7FBD else if c < 0xFA23 then if c < 0xFA21 then if c < 0xFA20 then 0 else 0x8612 else if c < 0xFA22
    then 0 else 0x8AF8 else if c < 0xFA26 then if c < 0xFA25 then 0 else 0x9038 else 0x90FD
  }

  opaque function FirstFromFA27(c: uint32): uint32
  {
    if c < 0xFA38 then if c < 0xFA31 then if c < 0xFA2D then if c < 0xFA2B then if c < 0xFA2A then 0 else 0x98EF else if c < 0xFA2C then 0x98FC else 0x9928
    else if c < 0xFA2F then if c < 0xFA2E then 0x9DB4 else 0x90DE else if c < 0xFA30 then 0x96B7 else 0x4FAE else if c < 0xFA35 then if c < 0xFA33 then if
    c < 0xFA32 then 0x50E7 else 0x514D else if c < 0xFA34 then 0x52C9 else 0x52E4 else if c < 0xFA37 then if c < 0xFA36 then 0x5351 else 0x559D else 0x5606
    else if c < 0xFA3F then if c < 0xFA3C then if c < 0xFA3A then if c < 0xFA39 then 0x5668 else 0x5840 else if c < 0xFA3B then 0x58A8 else 0x5C64 else if
    c < 0xFA3E then if c < 0xFA3D then 0x5C6E else 0x6094 else 0x6168 else if c < 0xFA43 then if c < 0xFA41 then if c < 0xFA40 then 0x618E else 0x61F2 else
    if c < 0xFA42 then 0x654F else 0x65E2 else if c < 0xFA45 then if c < 0xFA44 then 0x6691 else 0x6885 else 0x6D77
  }

  opaque function FirstFromFA46(c: uint32): uint32
  {
    if c < 0xFA55 then if c < 0xFA4E then if c < 0xFA4A then if c < 0xFA48 then if c < 0xFA47 then 0x6E1A else 0x6F22 else if c < 0xFA49 then 0x716E else
    0x722B else if c < 0xFA4C then if c < 0xFA4B then 0x7422 else 0x7891 else if c < 0xFA4D then 0x793E else 0x7949 else if c < 0xFA52 then if c < 0xFA50
    then if c < 0xFA4F then 0x7948 else 0x7950 else if c < 0xFA51 then 0x7956 else 0x795D else if c < 0xFA54 then if c < 0xFA53 then 0x798D else 0x798E else
    0x7A40 else if c < 0xFA5D then if c < 0xFA59 then if c < 0xFA57 then if c < 0xFA56 then 0x7A81 else 0x7BC0 else if c < 0xFA58 then 0x7DF4 else 0x7E09
    else if c < 0xFA5B then if c < 0xFA5A then 0x7E41 else 0x7F72 else if c < 0xFA5C then 0x8005 else 0x81ED else if c < 0xFA62 then if c < 0xFA60 then if
    c < 0xFA5F then 0x8279 else 0x8457 else if c < 0xFA61 then 0x8910 else 0x8996 else if c < 0xFA64 then if c < 0xFA63 then 0x8B01 else 0x8B39 else 0x8CD3
  }

  opaque function FirstFromFA65(c: uint32): uint32
  {
    if c < 0xFA75 then if c < 0xFA6D then if c < 0xFA69 then if c < 0xFA67 then if c < 0xFA66 then 0x8D08 else 0x8FB6 else if c < 0xFA68 then 0x9038 else
    0x96E3 else if c < 0xFA6B then if c < 0xFA6A then 0x97FF else 0x983B else if c < 0xFA6C then 0x6075 else 0x242EE else if c < 0xFA72 then if c < 0xFA70
    then if c < 0xFA6E then 0x8218 else 0 else if c < 0xFA71 then 0x4E26 else 0x51B5 else if c < 0xFA74 then if c < 0xFA73 then 0x5168 else 0x4F80 else
    0x5145 else if c < 0xFA7C then if c < 0xFA79 then if c < 0xFA77 then if c < 0xFA76 then 0x5180 else 0x52C7 else if c < 0xFA78 then 0x52FA else 0x559D
    else if c < 0xFA7B then if c < 0xFA7A then 0x5555 else 0x5599 else 0x55E2 else if c < 0xFA80 then if c < 0xFA7E then if c < 0xFA7D then 0x585A else
    0x58B3 else if c < 0xFA7F then 0x5944 else 0x5954 else if c < 0xFA82 then if c < 0xFA81 then 0x5A62 else 0x5B28 else 0x5ED2
  }

  opaque function FirstFromFA83(c: uint32): uint32
  {
    if c < 0xFA92 then if c < 0xFA8B then if c < 0xFA87 then if c < 0xFA85 then if c < 0xFA84 then 0x5ED9 else 0x5F69 else if c < 0xFA86 then 0x5FAD else
    0x60D8 else if c < 0xFA89 then if c < 0xFA88 then 0x614E else 0x6108 else if c < 0xFA8A then 0x618E else 0x6160 else if c < 0xFA8F then if c < 0xFA8D
    then if c < 0xFA8C then 0x61F2 else 0x6234 else if c < 0xFA8E then 0x63C4 else 0x641C else if c < 0xFA91 then if c < 0xFA90 then 0x6452 else 0x6556 else
    0x6674 else if c < 0xFA99 then if c < 0xFA96 then if c < 0xFA94 then if c < 0xFA93 then 0x6717 else 0x671B else if c < 0xFA95 then 0x6756 else 0x6B79
    else if c < 0xFA98 then if c < 0xFA97 then 0x6BBA else 0x6D41 else 0x6EDB else if c < 0xFA9D then if c < 0xFA9B then if c < 0xFA9A then 0x6ECB else
    0x6F22 else if c < 0xFA9C then 0x701E else 0x716E else if c < 0xFA9F then if c < 0xFA9E then 0x77A7 else 0x7235 else 0x72AF
  }

  opaque function FirstFromFAA0(c: uint32): uint32
  {
    if c < 0xFAAF then if c < 0xFAA8 then if c < 0xFAA4 then if c < 0xFAA2 then if c < 0xFAA1 then 0x732A else 0x7471 else if c < 0xFAA3 then 0x7506 else
    0x753B else if c < 0xFAA6 then if c < 0xFAA5 then 0x761D else 0x761F else if c < 0xFAA7 then 0x76CA else 0x76DB else if c < 0xFAAC then if c < 0xFAAA
    then if c < 0xFAA9 then 0x76F4 else 0x774A else if c < 0xFAAB then 0x7740 else 0x78CC else if c < 0xFAAE then if c < 0xFAAD then 0x7AB1 else 0x7BC0 else
    0x7C7B else if c < 0xFAB6 then if c < 0xFAB3 then if c < 0xFAB1 then if c < 0xFAB0 then 0x7D5B else 0x7DF4 else if c < 0xFAB2 then 0x7F3E else 0x8005
    else if c < 0xFAB5 then if c < 0xFAB4 then 0x8352 else 0x83EF else 0x8779 else if c < 0xFABA then if c < 0xFAB8 then if c < 0xFAB7 then 0x8941 else
    0x8986 else if c < 0xFAB9 then 0x8996 else 0x8ABF else if c < 0xFABC then if c < 0xFABB then 0x8AF8 else 0x8ACB else 0x8B01
  }

  opaque function FirstFromFABD(c: uint32): uint32
  {
    if c < 0xFACC then if c < 0xFAC5 then if c < 0xFAC1 then if c < 0xFABF then if c < 0xFABE then 0x8AFE else 0x8AED else if c < 0xFAC0 then 0x8B39 else
    0x8B8A else if c < 0xFAC3 then if c < 0xFAC2 then 0x8D08 else 0x8F38 else if c < 0xFAC4 then 0x9072 else 0x9199 else if c < 0xFAC9 then if c < 0xFAC7
    then if c < 0xFAC6 then 0x9276 else 0x967C else if c < 0xFAC8 then 0x96E3 else 0x9756 else if c < 0xFACB then if c < 0xFACA then 0x97DB else 0x97FF else
    0x980B else if c < 0xFAD4 then if c < 0xFAD0 then if c < 0xFACE then if c < 0xFACD then 0x983B else 0x9B12 else if c < 0xFACF then 0x9F9C else 0x2284A
    else if c < 0xFAD2 then if c < 0xFAD1 then 0x22844 else 0x233D5 else if c < 0xFAD3 then 0x3B9D else 0x4018 else if c < 0xFAD8 then if c < 0xFAD6 then if
    c < 0xFAD5 then 0x4039 else 0x25249 else if c < 0xFAD7 then 0x25CD0 else 0x27ED3 else if c < 0xFADA then if c < 0xFAD9 then 0x9F43 else 0x9F8E else 0
  }

  opaque function FirstFromFB1D(c: uint32): uint32
  {
    if c < 0xFB36 then if c < 0xFB2E then if c < 0xFB20 then if c < 0xFB1F then if c < 0xFB1E then 0x5D9 else 0 else 0x5F2 else if c < 0xFB2C then if
    c < 0xFB2A then 0 else 0x5E9 else 0xFB49 else if c < 0xFB33 then if c < 0xFB32 then if c < 0xFB31 then 0x5D0 else 0x5D1 else 0x5D2 else if c < 0xFB35
    then if c < 0xFB34 then 0x5D3 else 0x5D4 else 0x5D5 else if c < 0xFB3C then if c < 0xFB39 then if c < 0xFB38 then if c < 0xFB37 then 0x5D6 else 0 else
    0x5D8 else if c < 0xFB3B then if c < 0xFB3A then 0x5D9 else 0x5DA else 0x5DB else if c < 0xFB3F then if c < 0xFB3E then if c < 0xFB3D then 0x5DC else 0
    else 0x5DE else if c < 0xFB41 then if c < 0xFB40 then 0 else 0x5E0 else 0x5E1
  }

  opaque function FirstFromFB42(c: uint32): uint32
  {
    if c < 0xFB4E then if c < 0xFB48 then if c < 0xFB45 then if c < 0xFB44 then if c < 0xFB43 then 0 else 0x5E3 else 0x5E4 else if c < 0xFB47 then if
    c < 0xFB46 then 0 else 0x5E6 else 0x5E7 else if c < 0xFB4B then if c < 0xFB4A then if c < 0xFB49 then 0x5E8 else 0x5E9 else 0x5EA else if c < 0xFB4D then
    if c < 0xFB4C then 0x5D5 else 0x5D1 else 0x5DB else if c < 0x1109A then if c < 0x105CA then if c < 0x105C9 then if c < 0xFB4F then 0x5E4 else 0 else
    0x105D2 else if c == 0x105E4 then 0x105DA else 0 else if c < 0x1109D then if c < 0x1109C then if c < 0x1109B then 0x11099 else 0 else 0x1109B else if
    c == 0x110AB then 0x110A5 else 0
  }

  opaque function FirstFrom1112E(c: uint32): uint32
  {
    if c < 0x11392 then if c < 0x11384 then if c < 0x1134B then if c < 0x11130 then if c < 0x1112F then 0x11131 else 0x11132 else 0 else if c < 0x11383 then
    if c < 0x1134D then 0x11347 else 0 else 0x11382 else if c < 0x1138E then if c == 0x11385 then 0x11384 else 0 else if c < 0x11391 then if c < 0x1138F then
    0x1138B else 0 else 0x11390 else if c < 0x114BD then if c < 0x113C7 then if c == 0x113C5 then 0x113C2 else 0 else if c < 0x114BB then if c < 0x113C9 then
    0x113C2 else 0 else 0x114B9 else if c < 0x115BA then if c == 0x114BE then 0x114B9 else 0 else if c < 0x115BC then if c < 0x115BB then 0x115B8 else
    0x115B9 else 0
  }

  opaque function FirstFrom11938(c: uint32): uint32
  {
    if c < 0x16D6B then if c < 0x16127 then if c < 0x16124 then if c < 0x16121 then if c < 0x11939 then 0x11935 else 0 else 0x1611E else if c < 0x16126 then
    if c < 0x16125 then 0x16129 else 0x1611E else 0x16121 else if c < 0x16D68 then if c < 0x16129 then if c < 0x16128 then 0x16122 else 0x16121 else 0 else
    if c < 0x16D6A then if c < 0x16D69 then 0x16D67 else 0x16D63 else 0x16D69 else if c < 0x1D1BC then if c < 0x1D160 then if c < 0x1D15F then if c < 0x1D15E
    then 0 else 0x1D157 else 0x1D158 else if c < 0x1D1BB then if c < 0x1D165 then 0x1D15F else 0 else 0x1D1B9 else if c < 0x1D1BF then if c < 0x1D1BE then if
    c < 0x1D1BD then 0x1D1BA else 0x1D1BB else 0x1D1BC else if c < 0x1D1C1 then if c < 0x1D1C0 then 0x1D1BB else 0x1D1BC else 0
  }

  opaque function FirstFrom2F800(c: uint32): uint32
  {
    if c < 0x2F808 then if c < 0x2F804 then if c < 0x2F802 then if c < 0x2F801 then 0x4E3D else 0x4E38 else if c < 0x2F803 then 0x4E41 else 0x20122 else if
    c < 0x2F806 then if c < 0x2F805 then 0x4F60 else 0x4FAE else if c < 0x2F807 then 0x4FBB else 0x5002 else if c < 0x2F80C then if c < 0x2F80A then if
    c < 0x2F809 then 0x507A else 0x5099 else if c < 0x2F80B then 0x50E7 else 0x50CF else if c < 0x2F80E then if c < 0x2F80D then 0x349E else 0x2063A else if
    c < 0x2F80F then 0x514D else 0x5154
  }

  opaque function FirstFrom2F810(c: uint32): uint32
  {
    if c < 0x2F819 then if c < 0x2F815 then if c < 0x2F813 then if c < 0x2F812 then if c < 0x2F811 then 0x5164 else 0x5177 else 0x2051C else if c < 0x2F814
    then 0x34B9 else 0x5167 else if c < 0x2F817 then if c < 0x2F816 then 0x518D else 0x2054B else if c < 0x2F818 then 0x5197 else 0x51A4 else if c < 0x2F81D
    then if c < 0x2F81B then if c < 0x2F81A then 0x4ECC else 0x51AC else if c < 0x2F81C then 0x51B5 else 0x291DF else if c < 0x2F81F then if c < 0x2F81E then
    0x51F5 else 0x5203 else if c < 0x2F820 then 0x34DF else 0x523B
  }

  opaque function FirstFrom2F821(c: uint32): uint32
  {
    if c < 0x2F829 then if c < 0x2F825 then if c < 0x2F823 then if c < 0x2F822 then 0x5246 else 0x5272 else if c < 0x2F824 then 0x5277 else 0x3515 else if
    c < 0x2F827 then if c < 0x2F826 then 0x52C7 else 0x52C9 else if c < 0x2F828 then 0x52E4 else 0x52FA else if c < 0x2F82D then if c < 0x2F82B then if
    c < 0x2F82A then 0x5305 else 0x5306 else if c < 0x2F82C then 0x5317 else 0x5349 else if c < 0x2F82F then if c < 0x2F82E then 0x5351 else 0x535A else if
    c < 0x2F830 then 0x5373 else 0x537D
  }

  opaque function FirstFrom2F831(c: uint32): uint32
  {
    if c < 0x2F83C then if c < 0x2F838 then if c < 0x2F836 then if c < 0x2F835 then if c < 0x2F834 then 0x537F else 0x20A2C else 0x7070 else if c < 0x2F837
    then 0x53CA else 0x53DF else if c < 0x2F83A then if c < 0x2F839 then 0x20B63 else 0x53EB else if c < 0x2F83B then 0x53F1 else 0x5406 else if c < 0x2F840
    then if c < 0x2F83E then if c < 0x2F83D then 0x549E else 0x5438 else if c < 0x2F83F then 0x5448 else 0x5468 else if c < 0x2F842 then if c < 0x2F841 then
    0x54A2 else 0x54F6 else if c < 0x2F843 then 0x5510 else 0x5553
  }

  opaque function FirstFrom2F844(c: uint32): uint32
  {
    if c < 0x2F84D then if c < 0x2F849 then if c < 0x2F847 then if c < 0x2F845 then 0x5563 else 0x5584 else if c < 0x2F848 then 0x5599 else 0x55AB else if
    c < 0x2F84B then if c < 0x2F84A then 0x55B3 else 0x55C2 else if c < 0x2F84C then 0x5716 else 0x5606 else if c < 0x2F851 then if c < 0x2F84F then if
    c < 0x2F84E then 0x5717 else 0x5651 else if c < 0x2F850 then 0x5674 else 0x5207 else if c < 0x2F853 then if c < 0x2F852 then 0x58EE else 0x57CE else if
    c < 0x2F854 then 0x57F4 else 0x580D
  }

  opaque function FirstFrom2F855(c: uint32): uint32
  {
    if c < 0x2F85E then if c < 0x2F85A then if c < 0x2F858 then if c < 0x2F857 then if c < 0x2F856 then 0x578B else 0x5832 else 0x5831 else if c < 0x2F859
    then 0x58AC else 0x214E4 else if c < 0x2F85C then if c < 0x2F85B then 0x58F2 else 0x58F7 else if c < 0x2F85D then 0x5906 else 0x591A else if c < 0x2F862
    then if c < 0x2F860 then if c < 0x2F85F then 0x5922 else 0x5962 else if c < 0x2F861 then 0x216A8 else 0x216EA else if c < 0x2F864 then if c < 0x2F863
    then 0x59EC else 0x5A1B else if c < 0x2F865 then 0x5A27 else 0x59D8
  }

  opaque function FirstFrom2F866(c: uint32): uint32
  {
    if c < 0x2F870 then if c < 0x2F86C then if c < 0x2F869 then if c < 0x2F868 then if c < 0x2F867 then 0x5A66 else 0x36EE else 0x36FC else if c < 0x2F86A
    then 0x5B08 else 0x5B3E else if c < 0x2F86E then if c < 0x2F86D then 0x219C8 else 0x5BC3 else if c < 0x2F86F then 0x5BD8 else 0x5BE7 else if c < 0x2F874
    then if c < 0x2F872 then if c < 0x2F871 then 0x5BF3 else 0x21B18 else if c < 0x2F873 then 0x5BFF else 0x5C06 else if c < 0x2F876 then if c < 0x2F875 then
    0x5F53 else 0x5C22 else if c < 0x2F877 then 0x3781 else 0x5C60
  }

  opaque function FirstFrom2F878(c: uint32): uint32
  {
    if c < 0x2F881 then if c < 0x2F87D then if c < 0x2F87B then if c < 0x2F87A then if c < 0x2F879 then 0x5C6E else 0x5CC0 else 0x5C8D else if c < 0x2F87C
    then 0x21DE4 else 0x5D43 else if c < 0x2F87F then if c < 0x2F87E then 0x21DE6 else 0x5D6E else if c < 0x2F880 then 0x5D6B else 0x5D7C else if c < 0x2F885
    then if c < 0x2F883 then if c < 0x2F882 then 0x5DE1 else 0x5DE2 else if c < 0x2F884 then 0x382F else 0x5DFD else if c < 0x2F887 then if c < 0x2F886 then
    0x5E28 else 0x5E3D else if c < 0x2F888 then 0x5E69 else 0x3862
  }

  opaque function FirstFrom2F889(c: uint32): uint32
  {
    if c < 0x2F891 then if c < 0x2F88D then if c < 0x2F88B then if c < 0x2F88A then 0x22183 else 0x387C else if c < 0x2F88C then 0x5EB0 else 0x5EB3 else if
    c < 0x2F88F then if c < 0x2F88E then 0x5EB6 else 0x5ECA else if c < 0x2F890 then 0x2A392 else 0x5EFE else if c < 0x2F897 then if c < 0x2F894 then if
    c < 0x2F893 then 0x22331 else 0x8201 else if c < 0x2F896 then 0x5F22 else 0x38C7 else if c < 0x2F899 then if c < 0x2F898 then 0x232B8 else 0x261DA else
    if c < 0x2F89A then 0x5F62 else 0x5F6B
  }

  opaque function FirstFrom2F89B(c: uint32): uint32
  {
    if c < 0x2F8A4 then if c < 0x2F8A0 then if c < 0x2F89E then if c < 0x2F89D then if c < 0x2F89C then 0x38E3 else 0x5F9A else 0x5FCD else if c < 0x2F89F
    then 0x5FD7 else 0x5FF9 else if c < 0x2F8A2 then if c < 0x2F8A1 then 0x6081 else 0x393A else if c < 0x2F8A3 then 0x391C else 0x6094 else if c < 0x2F8A8
    then if c < 0x2F8A6 then if c < 0x2F8A5 then 0x226D4 else 0x60C7 else if c < 0x2F8A7 then 0x6148 else 0x614C else if c < 0x2F8AA then if c < 0x2F8A9 then
    0x614E else 0x614C else if c < 0x2F8AB then 0x617A else 0x618E
  }

  opaque function FirstFrom2F8AC(c: uint32): uint32
  {
    if c < 0x2F8B4 then if c < 0x2F8B0 then if c < 0x2F8AE then if c < 0x2F8AD then 0x61B2 else 0x61A4 else if c < 0x2F8AF then 0x61AF else 0x61DE else if
    c < 0x2F8B2 then if c < 0x2F8B1 then 0x61F2 else 0x61F6 else if c < 0x2F8B3 then 0x6210 else 0x621B else if c < 0x2F8B8 then if c < 0x2F8B6 then if
    c < 0x2F8B5 then 0x625D else 0x62B1 else if c < 0x2F8B7 then 0x62D4 else 0x6350 else if c < 0x2F8BA then if c < 0x2F8B9 then 0x22B0C else 0x633D else if
    c < 0x2F8BB then 0x62FC else 0x6368
  }

  opaque function FirstFrom2F8BC(c: uint32): uint32
  {
    if c < 0x2F8C5 then if c < 0x2F8C1 then if c < 0x2F8BF then if c < 0x2F8BE then if c < 0x2F8BD then 0x6383 else 0x63E4 else 0x22BF1 else if c < 0x2F8C0
    then 0x6422 else 0x63C5 else if c < 0x2F8C3 then if c < 0x2F8C2 then 0x63A9 else 0x3A2E else if c < 0x2F8C4 then 0x6469 else 0x647E else if c < 0x2F8C9
    then if c < 0x2F8C7 then if c < 0x2F8C6 then 0x649D else 0x6477 else if c < 0x2F8C8 then 0x3A6C else 0x654F else if c < 0x2F8CB then if c < 0x2F8CA then
    0x656C else 0x2300A else if c < 0x2F8CC then 0x65E3 else 0x66F8
  }

  opaque function FirstFrom2F8CD(c: uint32): uint32
  {
    if c < 0x2F8D5 then if c < 0x2F8D1 then if c < 0x2F8CF then if c < 0x2F8CE then 0x6649 else 0x3B19 else if c < 0x2F8D0 then 0x6691 else 0x3B08 else if
    c < 0x2F8D3 then if c < 0x2F8D2 then 0x3AE4 else 0x5192 else if c < 0x2F8D4 then 0x5195 else 0x6700 else if c < 0x2F8D9 then if c < 0x2F8D7 then if
    c < 0x2F8D6 then 0x669C else 0x80AD else if c < 0x2F8D8 then 0x43D9 else 0x6717 else if c < 0x2F8DB then if c < 0x2F8DA then 0x671B else 0x6721 else if
    c < 0x2F8DC then 0x675E else 0x6753
  }

  opaque function FirstFrom2F8DD(c: uint32): uint32
  {
    if c < 0x2F8E6 then if c < 0x2F8E2 then if c < 0x2F8E0 then if c < 0x2F8DF then if c < 0x2F8DE then 0x233C3 else 0x3B49 else 0x67FA else if c < 0x2F8E1
    then 0x6785 else 0x6852 else if c < 0x2F8E4 then if c < 0x2F8E3 then 0x6885 else 0x2346D else if c < 0x2F8E5 then 0x688E else 0x681F else if c < 0x2F8EA
    then if c < 0x2F8E8 then if c < 0x2F8E7 then 0x6914 else 0x3B9D else if c < 0x2F8E9 then 0x6942 else 0x69A3 else if c < 0x2F8EC then if c < 0x2F8EB then
    0x69EA else 0x6AA8 else if c < 0x2F8ED then 0x236A3 else 0x6ADB
  }

  opaque function FirstFrom2F8EE(c: uint32): uint32
  {
    if c < 0x2F8F7 then if c < 0x2F8F3 then if c < 0x2F8F1 then if c < 0x2F8F0 then if c < 0x2F8EF then 0x3C18 else 0x6B21 else 0x238A7 else if c < 0x2F8F2
    then 0x6B54 else 0x3C4E else if c < 0x2F8F5 then if c < 0x2F8F4 then 0x6B72 else 0x6B9F else if c < 0x2F8F6 then 0x6BBA else 0x6BBB else if c < 0x2F8FB
    then if c < 0x2F8F9 then if c < 0x2F8F8 then 0x23A8D else 0x21D0B else if c < 0x2F8FA then 0x23AFA else 0x6C4E else if c < 0x2F8FD then if c < 0x2F8FC
    then 0x23CBC else 0x6CBF else if c < 0x2F8FE then 0x6CCD else 0x6C67
  }

  opaque function FirstFrom2F8FF(c: uint32): uint32
  {
    if c < 0x2F908 then if c < 0x2F904 then if c < 0x2F902 then if c < 0x2F901 then if c < 0x2F900 then 0x6D16 else 0x6D3E else 0x6D77 else if c < 0x2F903
    then 0x6D41 else 0x6D69 else if c < 0x2F906 then if c < 0x2F905 then 0x6D78 else 0x6D85 else if c < 0x2F907 then 0x23D1E else 0x6D34 else if c < 0x2F90C
    then if c < 0x2F90A then if c < 0x2F909 then 0x6E2F else 0x6E6E else if c < 0x2F90B then 0x3D33 else 0x6ECB else if c < 0x2F90E then if c < 0x2F90D then
    0x6EC7 else 0x23ED1 else if c < 0x2F90F then 0x6DF9 else 0x6F6E
  }

  opaque function FirstFrom2F910(c: uint32): uint32
  {
    if c < 0x2F918 then if c < 0x2F914 then if c < 0x2F912 then if c < 0x2F911 then 0x23F5E else 0x23F8E else if c < 0x2F913 then 0x6FC6 else 0x7039 else if
    c < 0x2F916 then if c < 0x2F915 then 0x701E else 0x701B else if c < 0x2F917 then 0x3D96 else 0x704A else if c < 0x2F91C then if c < 0x2F91A then if
    c < 0x2F919 then 0x707D else 0x7077 else if c < 0x2F91B then 0x70AD else 0x20525 else if c < 0x2F91E then if c < 0x2F91D then 0x7145 else 0x24263 else if
    c < 0x2F91F then 0x719C else 0x243AB
  }

  opaque function FirstFrom2F920(c: uint32): uint32
  {
    if c < 0x2F929 then if c < 0x2F925 then if c < 0x2F923 then if c < 0x2F922 then if c < 0x2F921 then 0x7228 else 0x7235 else 0x7250 else if c < 0x2F924
    then 0x24608 else 0x7280 else if c < 0x2F927 then if c < 0x2F926 then 0x7295 else 0x24735 else if c < 0x2F928 then 0x24814 else 0x737A else if
    c < 0x2F92E then if c < 0x2F92B then if c < 0x2F92A then 0x738B else 0x3EAC else if c < 0x2F92C then 0x73A5 else 0x3EB8 else if c < 0x2F930 then if
    c < 0x2F92F then 0x7447 else 0x745C else if c < 0x2F931 then 0x7471 else 0x7485
  }

  opaque function FirstFrom2F932(c: uint32): uint32
  {
    if c < 0x2F93A then if c < 0x2F936 then if c < 0x2F934 then if c < 0x2F933 then 0x74CA else 0x3F1B else if c < 0x2F935 then 0x7524 else 0x24C36 else if
    c < 0x2F938 then if c < 0x2F937 then 0x753E else 0x24C92 else if c < 0x2F939 then 0x7570 else 0x2219F else if c < 0x2F93E then if c < 0x2F93C then if
    c < 0x2F93B then 0x7610 else 0x24FA1 else if c < 0x2F93D then 0x24FB8 else 0x25044 else if c < 0x2F940 then if c < 0x2F93F then 0x3FFC else 0x4008 else
    if c < 0x2F941 then 0x76F4 else 0x250F3
  }

  opaque function FirstFrom2F942(c: uint32): uint32
  {
    if c < 0x2F94C then if c < 0x2F948 then if c < 0x2F945 then if c < 0x2F944 then if c < 0x2F943 then 0x250F2 else 0x25119 else 0x25133 else if c < 0x2F946
    then 0x771E else 0x771F else if c < 0x2F94A then if c < 0x2F949 then 0x774A else 0x4039 else if c < 0x2F94B then 0x778B else 0x4046 else if c < 0x2F950
    then if c < 0x2F94E then if c < 0x2F94D then 0x4096 else 0x2541D else if c < 0x2F94F then 0x784E else 0x788C else if c < 0x2F952 then if c < 0x2F951 then
    0x78CC else 0x40E3 else if c < 0x2F953 then 0x25626 else 0x7956
  }

  opaque function FirstFrom2F954(c: uint32): uint32
  {
    if c < 0x2F95C then if c < 0x2F958 then if c < 0x2F956 then if c < 0x2F955 then 0x2569A else 0x256C5 else if c < 0x2F957 then 0x798F else 0x79EB else if
    c < 0x2F95A then if c < 0x2F959 then 0x412F else 0x7A40 else if c < 0x2F95B then 0x7A4A else 0x7A4F else if c < 0x2F961 then if c < 0x2F95F then if
    c < 0x2F95D then 0x2597C else 0x25AA7 else if c < 0x2F960 then 0x7AEE else 0x4202 else if c < 0x2F963 then if c < 0x2F962 then 0x25BAB else 0x7BC6 else
    if c < 0x2F964 then 0x7BC9 else 0x4227
  }

  opaque function FirstFrom2F965(c: uint32): uint32
  {
    if c < 0x2F96E then if c < 0x2F96A then if c < 0x2F968 then if c < 0x2F967 then if c < 0x2F966 then 0x25C80 else 0x7CD2 else 0x42A0 else if c < 0x2F969
    then 0x7CE8 else 0x7CE3 else if c < 0x2F96C then if c < 0x2F96B then 0x7D00 else 0x25F86 else if c < 0x2F96D then 0x7D63 else 0x4301 else if c < 0x2F972
    then if c < 0x2F970 then if c < 0x2F96F then 0x7DC7 else 0x7E02 else if c < 0x2F971 then 0x7E45 else 0x4334 else if c < 0x2F974 then if c < 0x2F973 then
    0x26228 else 0x26247 else if c < 0x2F975 then 0x4359 else 0x262D9
  }

  opaque function FirstFrom2F976(c: uint32): uint32
  {
    if c < 0x2F97F then if c < 0x2F97B then if c < 0x2F979 then if c < 0x2F978 then if c < 0x2F977 then 0x7F7A else 0x2633E else 0x7F95 else if c < 0x2F97A
    then 0x7FFA else 0x8005 else if c < 0x2F97D then if c < 0x2F97C then 0x264DA else 0x26523 else if c < 0x2F97E then 0x8060 else 0x265A8 else if
    c < 0x2F983 then if c < 0x2F981 then if c < 0x2F980 then 0x8070 else 0x2335F else if c < 0x2F982 then 0x43D5 else 0x80B2 else if c < 0x2F985 then if
    c < 0x2F984 then 0x8103 else 0x440B else if c < 0x2F986 then 0x813E else 0x5AB5
  }

  opaque function FirstFrom2F987(c: uint32): uint32
  {
    if c < 0x2F990 then if c < 0x2F98C then if c < 0x2F98A then if c < 0x2F989 then if c < 0x2F988 then 0x267A7 else 0x267B5 else 0x23393 else if c < 0x2F98B
    then 0x2339C else 0x8201 else if c < 0x2F98E then if c < 0x2F98D then 0x8204 else 0x8F9E else if c < 0x2F98F then 0x446B else 0x8291 else if c < 0x2F994
    then if c < 0x2F992 then if c < 0x2F991 then 0x828B else 0x829D else if c < 0x2F993 then 0x52B3 else 0x82B1 else if c < 0x2F996 then if c < 0x2F995 then
    0x82B3 else 0x82BD else if c < 0x2F997 then 0x82E6 else 0x26B3C
  }

  opaque function FirstFrom2F998(c: uint32): uint32
  {
    if c < 0x2F9A0 then if c < 0x2F99C then if c < 0x2F99A then if c < 0x2F999 then 0x82E5 else 0x831D else if c < 0x2F99B then 0x8363 else 0x83AD else if
    c < 0x2F99E then if c < 0x2F99D then 0x8323 else 0x83BD else if c < 0x2F99F then 0x83E7 else 0x8457 else if c < 0x2F9A4 then if c < 0x2F9A2 then if
    c < 0x2F9A1 then 0x8353 else 0x83CA else if c < 0x2F9A3 then 0x83CC else 0x83DC else if c < 0x2F9A6 then if c < 0x2F9A5 then 0x26C36 else 0x26D6B else if
    c < 0x2F9A7 then 0x26CD5 else 0x452B
  }

  opaque function FirstFrom2F9A8(c: uint32): uint32
  {
    if c < 0x2F9B1 then if c < 0x2F9AD then if c < 0x2F9AB then if c < 0x2F9AA then if c < 0x2F9A9 then 0x84F1 else 0x84F3 else 0x8516 else if c < 0x2F9AC
    then 0x273CA else 0x8564 else if c < 0x2F9AF then if c < 0x2F9AE then 0x26F2C else 0x455D else if c < 0x2F9B0 then 0x4561 else 0x26FB1 else if
    c < 0x2F9B5 then if c < 0x2F9B3 then if c < 0x2F9B2 then 0x270D2 else 0x456B else if c < 0x2F9B4 then 0x8650 else 0x865C else if c < 0x2F9B7 then if
    c < 0x2F9B6 then 0x8667 else 0x8669 else if c < 0x2F9B8 then 0x86A9 else 0x8688
  }

  opaque function FirstFrom2F9B9(c: uint32): uint32
  {
    if c < 0x2F9C2 then if c < 0x2F9BE then if c < 0x2F9BC then if c < 0x2F9BB then if c < 0x2F9BA then 0x870E else 0x86E2 else 0x8779 else if c < 0x2F9BD
    then 0x8728 else 0x876B else if c < 0x2F9C0 then if c < 0x2F9BF then 0x8786 else 0x45D7 else if c < 0x2F9C1 then 0x87E1 else 0x8801 else if c < 0x2F9C6
    then if c < 0x2F9C4 then if c < 0x2F9C3 then 0x45F9 else 0x8860 else if c < 0x2F9C5 then 0x8863 else 0x27667 else if c < 0x2F9C8 then if c < 0x2F9C7 then
    0x88D7 else 0x88DE else if c < 0x2F9C9 then 0x4635 else 0x88FA
  }

  opaque function FirstFrom2F9CA(c: uint32): uint32
  {
    if c < 0x2F9D3 then if c < 0x2F9CF then if c < 0x2F9CD then if c < 0x2F9CC then if c < 0x2F9CB then 0x34BB else 0x278AE else 0x27966 else if c < 0x2F9CE
    then 0x46BE else 0x46C7 else if c < 0x2F9D1 then if c < 0x2F9D0 then 0x8AA0 else 0x8AED else if c < 0x2F9D2 then 0x8B8A else 0x8C55 else if c < 0x2F9D7
    then if c < 0x2F9D5 then if c < 0x2F9D4 then 0x27CA8 else 0x8CAB else if c < 0x2F9D6 then 0x8CC1 else 0x8D1B else if c < 0x2F9D9 then if c < 0x2F9D8 then
    0x8D77 else 0x27F2F else if c < 0x2F9DA then 0x20804 else 0x8DCB
  }

  opaque function FirstFrom2F9DB(c: uint32): uint32
  {
    if c < 0x2F9E3 then if c < 0x2F9DF then if c < 0x2F9DD then if c < 0x2F9DC then 0x8DBC else 0x8DF0 else if c < 0x2F9DE then 0x208DE else 0x8ED4 else if
    c < 0x2F9E1 then if c < 0x2F9E0 then 0x8F38 else 0x285D2 else if c < 0x2F9E2 then 0x285ED else 0x9094 else if c < 0x2F9E7 then if c < 0x2F9E5 then if
    c < 0x2F9E4 then 0x90F1 else 0x9111 else if c < 0x2F9E6 then 0x2872E else 0x911B else if c < 0x2F9E9 then if c < 0x2F9E8 then 0x9238 else 0x92D7 else if
    c < 0x2F9EA then 0x92D8 else 0x927C
  }

  opaque function FirstFrom2F9EB(c: uint32): uint32
  {
    if c < 0x2F9F4 then if c < 0x2F9F0 then if c < 0x2F9EE then if c < 0x2F9ED then if c < 0x2F9EC then 0x93F9 else 0x9415 else 0x28BFA else if c < 0x2F9EF
    then 0x958B else 0x4995 else if c < 0x2F9F2 then if c < 0x2F9F1 then 0x95B7 else 0x28D77 else if c < 0x2F9F3 then 0x49E6 else 0x96C3 else if c < 0x2F9F8
    then if c < 0x2F9F6 then if c < 0x2F9F5 then 0x5DB2 else 0x9723 else if c < 0x2F9F7 then 0x29145 else 0x2921A else if c < 0x2F9FA then if c < 0x2F9F9
    then 0x4A6E else 0x4A76 else if c < 0x2F9FB then 0x97E0 else 0x2940A
  }

  opaque function FirstFrom2F9FC(c: uint32): uint32
  {
    if c < 0x2FA06 then if c < 0x2FA02 then if c < 0x2FA00 then if c < 0x2F9FE then if c < 0x2F9FD then 0x4AB2 else 0x29496 else 0x980B else if c < 0x2FA01
    then 0x9829 else 0x295B6 else if c < 0x2FA04 then if c < 0x2FA03 then 0x98E2 else 0x4B33 else if c < 0x2FA05 then 0x9929 else 0x99A7 else if c < 0x2FA0A
    then if c < 0x2FA08 then if c < 0x2FA07 then 0x99C2 else 0x99FE else if c < 0x2FA09 then 0x4BCE else 0x29B30 else if c < 0x2FA0C then if c < 0x2FA0B then
    0x9B12 else 0x9C40 else if c < 0x2FA0D then 0x9CFD else 0x4CCE
  }

  opaque function FirstFrom2FA0E(c: uint32): uint32
  {
    if c < 0x2FA17 then if c < 0x2FA13 then if c < 0x2FA11 then if c < 0x2FA10 then if c < 0x2FA0F then 0x4CED else 0x9D67 else 0x2A0CE else if c < 0x2FA12
    then 0x4CF8 else 0x2A105 else if c < 0x2FA15 then if c < 0x2FA14 then 0x2A20E else 0x2A291 else if c < 0x2FA16 then 0x9EBB else 0x4D56 else if
    c < 0x2FA1B then if c < 0x2FA19 then if c < 0x2FA18 then 0x9EF9 else 0x9EFE else if c < 0x2FA1A then 0x9F05 else 0x9F0F else if c < 0x2FA1D then if
    c < 0x2FA1C then 0x9F16 else 0x9F3B else if c < 0x2FA1E then 0x2A600 else 0
  }

  // The canonical decomposition, one step of it: the first character, or the only one. 0: there is none. Without Hangul.
  opaque function First(c: uint32): uint32
  {
    if c < 0x22E2 then if c < 0x1E1A then if c < 0x38E then if c < 0x17D then if c < 0x12E then if c < 0x109 then if c < 0xEC then FirstFrom0000(c) else
    FirstFrom00EC(c) else if c < 0x11B then FirstFrom0109(c) else FirstFrom011B(c) else if c < 0x159 then if c < 0x144 then FirstFrom012E(c) else
    FirstFrom0144(c) else if c < 0x16B then FirstFrom0159(c) else FirstFrom016B(c) else if c < 0x20E then if c < 0x1E8 then if c < 0x1D5 then
    FirstFrom017D(c) else FirstFrom01D5(c) else if c < 0x1FC then FirstFrom01E8(c) else FirstFrom01FC(c) else if c < 0x342 then if c < 0x220 then
    FirstFrom020E(c) else FirstFrom0220(c) else FirstFrom0342(c) else if c < 0xA36 then if c < 0x4E7 then if c < 0x452 then if c < 0x3D3 then
    FirstFrom038E(c) else FirstFrom03D3(c) else if c < 0x4D3 then FirstFrom0452(c) else FirstFrom04D3(c) else if c < 0x958 then if c < 0x622 then
    FirstFrom04E7(c) else FirstFrom0622(c) else FirstFrom0958(c) else if c < 0xFAD then if c < 0xDDB then if c < 0xBCA then FirstFrom0A36(c) else
    FirstFrom0BCA(c) else if c < 0xF73 then FirstFrom0DDB(c) else FirstFrom0F73(c) else if c < 0x1E09 then if c < 0x1B3B then FirstFrom0FAD(c) else
    FirstFrom1B3B(c) else FirstFrom1E09(c) else if c < 0x1F33 then if c < 0x1EAA then if c < 0x1E61 then if c < 0x1E3E then if c < 0x1E2C then
    FirstFrom1E1A(c) else FirstFrom1E2C(c) else if c < 0x1E50 then FirstFrom1E3E(c) else FirstFrom1E50(c) else if c < 0x1E84 then if c < 0x1E73 then
    FirstFrom1E61(c) else FirstFrom1E73(c) else if c < 0x1E96 then FirstFrom1E84(c) else FirstFrom1E96(c) else if c < 0x1EF0 then if c < 0x1ECD then if
    c < 0x1EBC then FirstFrom1EAA(c) else FirstFrom1EBC(c) else if c < 0x1EDF then FirstFrom1ECD(c) else FirstFrom1EDF(c) else if c < 0x1F1D then if
    c < 0x1F08 then FirstFrom1EF0(c) else FirstFrom1F08(c) else FirstFrom1F1D(c) else if c < 0x1FB7 then if c < 0x1F82 then if c < 0x1F5C then if c < 0x1F46
    then FirstFrom1F33(c) else FirstFrom1F46(c) else if c < 0x1F6F then FirstFrom1F5C(c) else FirstFrom1F6F(c) else if c < 0x1FA5 then if c < 0x1F93 then
    FirstFrom1F82(c) else FirstFrom1F93(c) else FirstFrom1FA5(c) else if c < 0x21CE then if c < 0x1FE7 then if c < 0x1FCC then FirstFrom1FB7(c) else
    FirstFrom1FCC(c) else if c < 0x1FFC then FirstFrom1FE7(c) else FirstFrom1FFC(c) else if c < 0x2279 then if c < 0x2248 then FirstFrom21CE(c) else
    FirstFrom2248(c) else FirstFrom2279(c) else if c < 0x2F831 then if c < 0xFA07 then if c < 0xF93B then if c < 0x30B9 then if c < 0x3062 then if c < 0x3050
    then FirstFrom22E2(c) else FirstFrom3050(c) else if c < 0x307E then FirstFrom3062(c) else FirstFrom307E(c) else if c < 0xF900 then if c < 0x30D2 then
    FirstFrom30B9(c) else FirstFrom30D2(c) else if c < 0xF91E then FirstFromF900(c) else FirstFromF91E(c) else if c < 0xF9AF then if c < 0xF975 then if
    c < 0xF958 then FirstFromF93B(c) else FirstFromF958(c) else if c < 0xF992 then FirstFromF975(c) else FirstFromF992(c) else if c < 0xF9EA then if
    c < 0xF9CC then FirstFromF9AF(c) else FirstFromF9CC(c) else FirstFromF9EA(c) else if c < 0xFB1D then if c < 0xFA83 then if c < 0xFA46 then if c < 0xFA27
    then FirstFromFA07(c) else FirstFromFA27(c) else if c < 0xFA65 then FirstFromFA46(c) else FirstFromFA65(c) else if c < 0xFABD then if c < 0xFAA0 then
    FirstFromFA83(c) else FirstFromFAA0(c) else FirstFromFABD(c) else if c < 0x2F800 then if c < 0x1112E then if c < 0xFB42 then FirstFromFB1D(c) else
    FirstFromFB42(c) else if c < 0x11938 then FirstFrom1112E(c) else FirstFrom11938(c) else if c < 0x2F821 then if c < 0x2F810 then FirstFrom2F800(c) else
    FirstFrom2F810(c) else FirstFrom2F821(c) else if c < 0x2F932 then if c < 0x2F8BC then if c < 0x2F878 then if c < 0x2F855 then if c < 0x2F844 then
    FirstFrom2F831(c) else FirstFrom2F844(c) else if c < 0x2F866 then FirstFrom2F855(c) else FirstFrom2F866(c) else if c < 0x2F89B then if c < 0x2F889 then
    FirstFrom2F878(c) else FirstFrom2F889(c) else if c < 0x2F8AC then FirstFrom2F89B(c) else FirstFrom2F8AC(c) else if c < 0x2F8FF then if c < 0x2F8DD then
    if c < 0x2F8CD then FirstFrom2F8BC(c) else FirstFrom2F8CD(c) else if c < 0x2F8EE then FirstFrom2F8DD(c) else FirstFrom2F8EE(c) else if c < 0x2F920 then
    if c < 0x2F910 then FirstFrom2F8FF(c) else FirstFrom2F910(c) else FirstFrom2F920(c) else if c < 0x2F9A8 then if c < 0x2F976 then if c < 0x2F954 then if
    c < 0x2F942 then FirstFrom2F932(c) else FirstFrom2F942(c) else if c < 0x2F965 then FirstFrom2F954(c) else FirstFrom2F965(c) else if c < 0x2F998 then if
    c < 0x2F987 then FirstFrom2F976(c) else FirstFrom2F987(c) else FirstFrom2F998(c) else if c < 0x2F9EB then if c < 0x2F9CA then if c < 0x2F9B9 then
    FirstFrom2F9A8(c) else FirstFrom2F9B9(c) else if c < 0x2F9DB then FirstFrom2F9CA(c) else FirstFrom2F9DB(c) else if c < 0x2FA0E then if c < 0x2F9FC then
    FirstFrom2F9EB(c) else FirstFrom2F9FC(c) else FirstFrom2FA0E(c)
  }

  opaque function SecondFrom0000(c: uint32): uint32
  {
    if c < 0xCB then if c < 0xC5 then if c < 0xC2 then if c < 0xC1 then if c < 0xC0 then 0 else 0x300 else 0x301 else if c < 0xC4 then if c < 0xC3 then 0x302
    else 0x303 else 0x308 else if c < 0xC8 then if c < 0xC7 then if c < 0xC6 then 0x30A else 0 else 0x327 else if c < 0xCA then if c < 0xC9 then 0x300 else
    0x301 else 0x302 else if c < 0xD1 then if c < 0xCE then if c < 0xCD then if c < 0xCC then 0x308 else 0x300 else 0x301 else if c < 0xD0 then if c < 0xCF
    then 0x302 else 0x308 else 0 else if c < 0xD4 then if c < 0xD3 then if c < 0xD2 then 0x303 else 0x300 else 0x301 else if c < 0xD6 then if c < 0xD5 then
    0x302 else 0x303 else 0x308
  }

  opaque function SecondFrom00D7(c: uint32): uint32
  {
    if c < 0xE5 then if c < 0xDE then if c < 0xDB then if c < 0xDA then if c < 0xD9 then 0 else 0x300 else 0x301 else if c < 0xDD then if c < 0xDC then 0x302
    else 0x308 else 0x301 else if c < 0xE2 then if c < 0xE1 then if c < 0xE0 then 0 else 0x300 else 0x301 else if c < 0xE4 then if c < 0xE3 then 0x302 else
    0x303 else 0x308 else if c < 0xEB then if c < 0xE8 then if c < 0xE7 then if c < 0xE6 then 0x30A else 0 else 0x327 else if c < 0xEA then if c < 0xE9 then
    0x300 else 0x301 else 0x302 else if c < 0xEE then if c < 0xED then if c < 0xEC then 0x308 else 0x300 else 0x301 else if c < 0xF0 then if c < 0xEF then
    0x302 else 0x308 else 0
  }

  opaque function SecondFrom00F1(c: uint32): uint32
  {
    if c < 0xFE then if c < 0xF7 then if c < 0xF4 then if c < 0xF3 then if c < 0xF2 then 0x303 else 0x300 else 0x301 else if c < 0xF6 then if c < 0xF5 then
    0x302 else 0x303 else 0x308 else if c < 0xFB then if c < 0xFA then if c < 0xF9 then 0 else 0x300 else 0x301 else if c < 0xFD then if c < 0xFC then 0x302
    else 0x308 else 0x301 else if c < 0x108 then if c < 0x102 then if c < 0x100 then if c < 0xFF then 0 else 0x308 else 0x304 else if c < 0x106 then if
    c < 0x104 then 0x306 else 0x328 else 0x301 else if c < 0x110 then if c < 0x10C then if c < 0x10A then 0x302 else 0x307 else 0x30C else if c < 0x114 then
    if c < 0x112 then 0 else 0x304 else 0x306
  }

  opaque function SecondFrom0116(c: uint32): uint32
  {
    if c < 0x12E then if c < 0x122 then if c < 0x11C then if c < 0x11A then if c < 0x118 then 0x307 else 0x328 else 0x30C else if c < 0x120 then if c < 0x11E
    then 0x302 else 0x306 else 0x307 else if c < 0x128 then if c < 0x126 then if c < 0x124 then 0x327 else 0x302 else 0 else if c < 0x12C then if c < 0x12A
    then 0x303 else 0x304 else 0x306 else if c < 0x139 then if c < 0x134 then if c < 0x131 then if c < 0x130 then 0x328 else 0x307 else 0 else if c < 0x138
    then if c < 0x136 then 0x302 else 0x327 else 0 else if c < 0x13F then if c < 0x13D then if c < 0x13B then 0x301 else 0x327 else 0x30C else if c < 0x145
    then if c < 0x143 then 0 else 0x301 else 0x327
  }

  opaque function SecondFrom0147(c: uint32): uint32
  {
    if c < 0x160 then if c < 0x154 then if c < 0x14E then if c < 0x14C then if c < 0x149 then 0x30C else 0 else 0x304 else if c < 0x152 then if c < 0x150
    then 0x306 else 0x30B else 0 else if c < 0x15A then if c < 0x158 then if c < 0x156 then 0x301 else 0x327 else 0x30C else if c < 0x15E then if c < 0x15C
    then 0x301 else 0x302 else 0x327 else if c < 0x16C then if c < 0x166 then if c < 0x164 then if c < 0x162 then 0x30C else 0x327 else 0x30C else if
    c < 0x16A then if c < 0x168 then 0 else 0x303 else 0x304 else if c < 0x172 then if c < 0x170 then if c < 0x16E then 0x306 else 0x30A else 0x30B else if
    c < 0x178 then if c < 0x174 then 0x328 else 0x302 else 0x308
  }

  opaque function SecondFrom0179(c: uint32): uint32
  {
    if c < 0x1DB then if c < 0x1AF then if c < 0x17F then if c < 0x17D then if c < 0x17B then 0x301 else 0x307 else 0x30C else if c < 0x1A2 then if c < 0x1A0
    then 0 else 0x31B else 0 else if c < 0x1D5 then if c < 0x1CD then if c < 0x1B1 then 0x31B else 0 else 0x30C else if c < 0x1D9 then if c < 0x1D7 then
    0x304 else 0x301 else 0x30C else if c < 0x1EC then if c < 0x1E4 then if c < 0x1DE then if c < 0x1DD then 0x300 else 0 else 0x304 else if c < 0x1EA then
    if c < 0x1E6 then 0 else 0x30C else 0x328 else if c < 0x1F4 then if c < 0x1F1 then if c < 0x1EE then 0x304 else 0x30C else 0 else if c < 0x1F8 then if
    c < 0x1F6 then 0x301 else 0 else 0x300
  }

  opaque function SecondFrom01FA(c: uint32): uint32
  {
    if c < 0x216 then if c < 0x20A then if c < 0x204 then if c < 0x202 then if c < 0x200 then 0x301 else 0x30F else 0x311 else if c < 0x208 then if c < 0x206
    then 0x30F else 0x311 else 0x30F else if c < 0x210 then if c < 0x20E then if c < 0x20C then 0x311 else 0x30F else 0x311 else if c < 0x214 then if
    c < 0x212 then 0x30F else 0x311 else 0x30F else if c < 0x228 then if c < 0x21E then if c < 0x21C then if c < 0x218 then 0x311 else 0x326 else 0 else if
    c < 0x226 then if c < 0x220 then 0x30C else 0 else 0x307 else if c < 0x230 then if c < 0x22E then if c < 0x22A then 0x327 else 0x304 else 0x307 else if
    c < 0x344 then if c < 0x234 then 0x304 else 0 else 0x301
  }

  opaque function SecondFrom0345(c: uint32): uint32
  {
    if c < 0x3CA then if c < 0x38D then if c < 0x388 then if c < 0x387 then if c < 0x385 then 0 else 0x301 else 0 else if c == 0x38B then 0 else 0x301 else
    if c < 0x3AA then if c < 0x391 then if c < 0x38E then 0 else 0x301 else 0 else if c < 0x3B1 then if c < 0x3AC then 0x308 else 0x301 else 0 else if
    c < 0x400 then if c < 0x3D3 then if c < 0x3CF then if c < 0x3CC then 0x308 else 0x301 else 0 else if c < 0x3D5 then if c < 0x3D4 then 0x301 else 0x308
    else 0 else if c < 0x403 then if c < 0x402 then if c < 0x401 then 0x300 else 0x308 else 0 else if c < 0x407 then if c < 0x404 then 0x301 else 0 else
    0x308
  }

  opaque function SecondFrom0408(c: uint32): uint32
  {
    if c < 0x453 then if c < 0x41A then if c < 0x40E then if c < 0x40D then if c < 0x40C then 0 else 0x301 else 0x300 else if c < 0x419 then if c < 0x40F
    then 0x306 else 0 else 0x306 else if c < 0x450 then if c == 0x439 then 0x306 else 0 else if c < 0x452 then if c < 0x451 then 0x300 else 0x308 else 0 else
    if c < 0x45E then if c < 0x458 then if c < 0x457 then if c < 0x454 then 0x301 else 0 else 0x308 else if c < 0x45D then if c < 0x45C then 0 else 0x301
    else 0x300 else if c < 0x478 then if c < 0x476 then if c < 0x45F then 0x306 else 0 else 0x30F else if c < 0x4C3 then if c < 0x4C1 then 0 else 0x306 else
    0
  }

  opaque function SecondFrom04D0(c: uint32): uint32
  {
    if c < 0x4F0 then if c < 0x4E0 then if c < 0x4D6 then if c < 0x4D4 then if c < 0x4D2 then 0x306 else 0x308 else 0 else if c < 0x4DA then if c < 0x4D8
    then 0x306 else 0 else 0x308 else if c < 0x4E8 then if c < 0x4E4 then if c < 0x4E2 then 0 else 0x304 else 0x308 else if c < 0x4EE then if c < 0x4EA then
    0 else 0x308 else 0x304 else if c < 0x622 then if c < 0x4F6 then if c < 0x4F4 then if c < 0x4F2 then 0x308 else 0x30B else 0x308 else if c < 0x4FA then
    if c < 0x4F8 then 0 else 0x308 else 0 else if c < 0x626 then if c < 0x625 then if c < 0x623 then 0x653 else 0x654 else 0x655 else if c < 0x6C0 then if
    c < 0x627 then 0x654 else 0 else 0x654
  }

  opaque function SecondFrom06C1(c: uint32): uint32
  {
    if c < 0x960 then if c < 0x92A then if c < 0x6D3 then if c == 0x6C2 then 0x654 else 0 else if c < 0x929 then if c < 0x6D4 then 0x654 else 0 else 0x93C
    else if c < 0x934 then if c == 0x931 then 0x93C else 0 else if c < 0x958 then if c < 0x935 then 0x93C else 0 else 0x93C else if c < 0x9DF then if
    c < 0x9CD then if c < 0x9CC then if c < 0x9CB then 0 else 0x9BE else 0x9D7 else if c < 0x9DE then if c < 0x9DC then 0 else 0x9BC else 0 else if c < 0xA34
    then if c < 0xA33 then if c < 0x9E0 then 0x9BC else 0 else 0xA3C else if c == 0xA36 then 0xA3C else 0
  }

  opaque function SecondFrom0A59(c: uint32): uint32
  {
    if c < 0xB95 then if c < 0xB4B then if c < 0xA5F then if c < 0xA5E then if c < 0xA5C then 0xA3C else 0 else 0xA3C else if c == 0xB48 then 0xB56 else 0
    else if c < 0xB5C then if c < 0xB4D then if c < 0xB4C then 0xB3E else 0xB57 else 0 else if c < 0xB94 then if c < 0xB5E then 0xB3C else 0 else 0xBD7 else
    if c < 0xCC0 then if c < 0xBCD then if c < 0xBCC then if c < 0xBCA then 0 else 0xBBE else 0xBD7 else if c == 0xC48 then 0xC56 else 0 else if c < 0xCC8
    then if c < 0xCC7 then if c < 0xCC1 then 0xCD5 else 0 else 0xCD5 else if c < 0xCCA then if c < 0xCC9 then 0xCD6 else 0 else 0xCC2
  }

  opaque function SecondFrom0CCB(c: uint32): uint32
  {
    if c < 0xF44 then if c < 0xDDB then if c < 0xD4C then if c < 0xD4A then if c < 0xCCC then 0xCD5 else 0 else 0xD3E else if c < 0xDDA then if c < 0xD4D
    then 0xD57 else 0 else 0xDCA else if c < 0xDDE then if c < 0xDDD then if c < 0xDDC then 0 else 0xDCF else 0xDCA else if c < 0xF43 then if c < 0xDDF then
    0xDDF else 0 else 0xFB7 else if c < 0xF58 then if c < 0xF52 then if c == 0xF4D then 0xFB7 else 0 else if c < 0xF57 then if c < 0xF53 then 0xFB7 else 0
    else 0xFB7 else if c < 0xF69 then if c == 0xF5C then 0xFB7 else 0 else if c < 0xF73 then if c < 0xF6A then 0xFB5 else 0 else 0xF72
  }

  opaque function SecondFrom0F74(c: uint32): uint32
  {
    if c < 0xFA2 then if c < 0xF81 then if c < 0xF77 then if c < 0xF76 then if c < 0xF75 then 0 else 0xF74 else 0xF80 else if c == 0xF78 then 0xF80 else 0
    else if c < 0xF94 then if c < 0xF93 then if c < 0xF82 then 0xF80 else 0 else 0xFB7 else if c == 0xF9D then 0xFB7 else 0 else if c < 0xFB9 then if
    c < 0xFA8 then if c < 0xFA7 then if c < 0xFA3 then 0xFB7 else 0 else 0xFB7 else if c == 0xFAC then 0xFB7 else 0 else if c < 0x1027 then if c < 0x1026
    then if c < 0xFBA then 0xFB5 else 0 else 0x102E else if c == 0x1B06 then 0x1B35 else 0
  }

  opaque function SecondFrom1B08(c: uint32): uint32
  {
    if c < 0x1B3D then if c < 0x1B0E then if c < 0x1B0B then if c == 0x1B09 then 0 else 0x1B35 else if c == 0x1B0C then 0x1B35 else 0 else if c < 0x1B13 then
    if c < 0x1B12 then if c < 0x1B0F then 0x1B35 else 0 else 0x1B35 else if c == 0x1B3B then 0x1B35 else 0 else if c < 0x1E00 then if c < 0x1B42 then if
    c < 0x1B40 then if c < 0x1B3E then 0x1B35 else 0 else 0x1B35 else if c == 0x1B43 then 0x1B35 else 0 else if c < 0x1E06 then if c < 0x1E04 then if
    c < 0x1E02 then 0x325 else 0x307 else 0x323 else if c < 0x1E0A then if c < 0x1E08 then 0x331 else 0x301 else 0x307
  }

  opaque function SecondFrom1E0C(c: uint32): uint32
  {
    if c < 0x1E24 then if c < 0x1E18 then if c < 0x1E12 then if c < 0x1E10 then if c < 0x1E0E then 0x323 else 0x331 else 0x327 else if c < 0x1E16 then if
    c < 0x1E14 then 0x32D else 0x300 else 0x301 else if c < 0x1E1E then if c < 0x1E1C then if c < 0x1E1A then 0x32D else 0x330 else 0x306 else if c < 0x1E22
    then if c < 0x1E20 then 0x307 else 0x304 else 0x307 else if c < 0x1E32 then if c < 0x1E2A then if c < 0x1E28 then if c < 0x1E26 then 0x323 else 0x308
    else 0x327 else if c < 0x1E2E then if c < 0x1E2C then 0x32E else 0x330 else 0x301 else if c < 0x1E38 then if c < 0x1E36 then if c < 0x1E34 then 0x323
    else 0x331 else 0x323 else if c < 0x1E3C then if c < 0x1E3A then 0x304 else 0x331 else 0x32D
  }

  opaque function SecondFrom1E3E(c: uint32): uint32
  {
    if c < 0x1E5A then if c < 0x1E4A then if c < 0x1E44 then if c < 0x1E42 then if c < 0x1E40 then 0x301 else 0x307 else 0x323 else if c < 0x1E48 then if
    c < 0x1E46 then 0x307 else 0x323 else 0x331 else if c < 0x1E50 then if c < 0x1E4E then if c < 0x1E4C then 0x32D else 0x301 else 0x308 else if c < 0x1E56
    then if c < 0x1E52 then 0x300 else 0x301 else 0x307 else if c < 0x1E6C then if c < 0x1E60 then if c < 0x1E5E then if c < 0x1E5C then 0x323 else 0x304
    else 0x331 else if c < 0x1E64 then if c < 0x1E62 then 0x307 else 0x323 else 0x307 else if c < 0x1E72 then if c < 0x1E70 then if c < 0x1E6E then 0x323
    else 0x331 else 0x32D else if c < 0x1E76 then if c < 0x1E74 then 0x324 else 0x330 else 0x32D
  }

  opaque function SecondFrom1E78(c: uint32): uint32
  {
    if c < 0x1E90 then if c < 0x1E84 then if c < 0x1E7E then if c < 0x1E7C then if c < 0x1E7A then 0x301 else 0x308 else 0x303 else if c < 0x1E82 then if
    c < 0x1E80 then 0x323 else 0x300 else 0x301 else if c < 0x1E8A then if c < 0x1E88 then if c < 0x1E86 then 0x308 else 0x307 else 0x323 else if c < 0x1E8E
    then if c < 0x1E8C then 0x307 else 0x308 else 0x307 else if c < 0x1E9B then if c < 0x1E97 then if c < 0x1E94 then if c < 0x1E92 then 0x302 else 0x323
    else 0x331 else if c < 0x1E9A then if c < 0x1E98 then 0x308 else 0x30A else 0 else if c < 0x1EA2 then if c < 0x1EA0 then if c < 0x1E9C then 0x307 else 0
    else 0x323 else if c < 0x1EA6 then if c < 0x1EA4 then 0x309 else 0x301 else 0x300
  }

  opaque function SecondFrom1EA8(c: uint32): uint32
  {
    if c < 0x1EC0 then if c < 0x1EB4 then if c < 0x1EAE then if c < 0x1EAC then if c < 0x1EAA then 0x309 else 0x303 else 0x302 else if c < 0x1EB2 then if
    c < 0x1EB0 then 0x301 else 0x300 else 0x309 else if c < 0x1EBA then if c < 0x1EB8 then if c < 0x1EB6 then 0x303 else 0x306 else 0x323 else if c < 0x1EBE
    then if c < 0x1EBC then 0x309 else 0x303 else 0x301 else if c < 0x1ECE then if c < 0x1EC6 then if c < 0x1EC4 then if c < 0x1EC2 then 0x300 else 0x309
    else 0x303 else if c < 0x1ECA then if c < 0x1EC8 then 0x302 else 0x309 else 0x323 else if c < 0x1ED4 then if c < 0x1ED2 then if c < 0x1ED0 then 0x309
    else 0x301 else 0x300 else if c < 0x1ED8 then if c < 0x1ED6 then 0x309 else 0x303 else 0x302
  }

  opaque function SecondFrom1EDA(c: uint32): uint32
  {
    if c < 0x1EF4 then if c < 0x1EE8 then if c < 0x1EE0 then if c < 0x1EDE then if c < 0x1EDC then 0x301 else 0x300 else 0x309 else if c < 0x1EE6 then if
    c < 0x1EE2 then 0x303 else 0x323 else 0x309 else if c < 0x1EEE then if c < 0x1EEC then if c < 0x1EEA then 0x301 else 0x300 else 0x309 else if c < 0x1EF2
    then if c < 0x1EF0 then 0x303 else 0x323 else 0x300 else if c < 0x1F02 then if c < 0x1EFA then if c < 0x1EF8 then if c < 0x1EF6 then 0x323 else 0x309
    else 0x303 else if c < 0x1F01 then if c < 0x1F00 then 0 else 0x313 else 0x314 else if c < 0x1F08 then if c < 0x1F06 then if c < 0x1F04 then 0x300 else
    0x301 else 0x342 else if c < 0x1F0A then if c < 0x1F09 then 0x313 else 0x314 else 0x300
  }

  opaque function SecondFrom1F0C(c: uint32): uint32
  {
    if c < 0x1F20 then if c < 0x1F16 then if c < 0x1F11 then if c < 0x1F10 then if c < 0x1F0E then 0x301 else 0x342 else 0x313 else if c < 0x1F14 then if
    c < 0x1F12 then 0x314 else 0x300 else 0x301 else if c < 0x1F1A then if c < 0x1F19 then if c < 0x1F18 then 0 else 0x313 else 0x314 else if c < 0x1F1E then
    if c < 0x1F1C then 0x300 else 0x301 else 0 else if c < 0x1F29 then if c < 0x1F24 then if c < 0x1F22 then if c < 0x1F21 then 0x313 else 0x314 else 0x300
    else if c < 0x1F28 then if c < 0x1F26 then 0x301 else 0x342 else 0x313 else if c < 0x1F2E then if c < 0x1F2C then if c < 0x1F2A then 0x314 else 0x300
    else 0x301 else if c < 0x1F31 then if c < 0x1F30 then 0x342 else 0x313 else 0x314
  }

  opaque function SecondFrom1F32(c: uint32): uint32
  {
    if c < 0x1F46 then if c < 0x1F3C then if c < 0x1F38 then if c < 0x1F36 then if c < 0x1F34 then 0x300 else 0x301 else 0x342 else if c < 0x1F3A then if
    c < 0x1F39 then 0x313 else 0x314 else 0x300 else if c < 0x1F41 then if c < 0x1F40 then if c < 0x1F3E then 0x301 else 0x342 else 0x313 else if c < 0x1F44
    then if c < 0x1F42 then 0x314 else 0x300 else 0x301 else if c < 0x1F50 then if c < 0x1F4A then if c < 0x1F49 then if c < 0x1F48 then 0 else 0x313 else
    0x314 else if c < 0x1F4E then if c < 0x1F4C then 0x300 else 0x301 else 0 else if c < 0x1F54 then if c < 0x1F52 then if c < 0x1F51 then 0x313 else 0x314
    else 0x300 else if c < 0x1F58 then if c < 0x1F56 then 0x301 else 0x342 else 0
  }

  opaque function SecondFrom1F59(c: uint32): uint32
  {
    if c < 0x1F68 then if c < 0x1F5F then if c < 0x1F5C then if c < 0x1F5B then if c < 0x1F5A then 0x314 else 0 else 0x300 else if c == 0x1F5D then 0x301
    else 0 else if c < 0x1F62 then if c < 0x1F61 then if c < 0x1F60 then 0x342 else 0x313 else 0x314 else if c < 0x1F66 then if c < 0x1F64 then 0x300 else
    0x301 else 0x342 else if c < 0x1F71 then if c < 0x1F6C then if c < 0x1F6A then if c < 0x1F69 then 0x313 else 0x314 else 0x300 else if c < 0x1F70 then if
    c < 0x1F6E then 0x301 else 0x342 else 0x300 else if c < 0x1F74 then if c == 0x1F72 then 0x300 else 0 else if c == 0x1F75 then 0 else 0x300
  }

  opaque function SecondFrom1F77(c: uint32): uint32
  {
    if c < 0x1FB6 then if c < 0x1F7D then if c < 0x1F7A then if c == 0x1F78 then 0x300 else 0 else if c == 0x1F7B then 0 else 0x300 else if c < 0x1FB1 then
    if c < 0x1FB0 then if c < 0x1F80 then 0 else 0x345 else 0x306 else if c < 0x1FB5 then if c < 0x1FB2 then 0x304 else 0x345 else 0 else if c < 0x1FBC then
    if c < 0x1FB9 then if c < 0x1FB8 then if c < 0x1FB7 then 0x342 else 0x345 else 0x306 else if c < 0x1FBB then if c < 0x1FBA then 0x304 else 0x300 else 0
    else if c < 0x1FC2 then if c < 0x1FC1 then if c < 0x1FBD then 0x345 else 0 else 0x342 else if c < 0x1FC6 then if c < 0x1FC5 then 0x345 else 0 else 0x342
  }

  opaque function SecondFrom1FC7(c: uint32): uint32
  {
    if c < 0x1FD3 then if c < 0x1FCD then if c < 0x1FCA then if c < 0x1FC9 then if c < 0x1FC8 then 0x345 else 0x300 else 0 else if c < 0x1FCC then if
    c < 0x1FCB then 0x300 else 0 else 0x345 else if c < 0x1FD0 then if c < 0x1FCF then if c < 0x1FCE then 0x300 else 0x301 else 0x342 else if c < 0x1FD2 then
    if c < 0x1FD1 then 0x306 else 0x304 else 0x300 else if c < 0x1FDD then if c < 0x1FD9 then if c < 0x1FD8 then if c < 0x1FD6 then 0 else 0x342 else 0x306
    else if c < 0x1FDB then if c < 0x1FDA then 0x304 else 0x300 else 0 else if c < 0x1FE0 then if c < 0x1FDF then if c < 0x1FDE then 0x300 else 0x301 else
    0x342 else if c < 0x1FE2 then if c < 0x1FE1 then 0x306 else 0x304 else 0x300
  }

  opaque function SecondFrom1FE3(c: uint32): uint32
  {
    if c < 0x1FF5 then if c < 0x1FEA then if c < 0x1FE6 then if c < 0x1FE5 then if c < 0x1FE4 then 0 else 0x313 else 0x314 else if c < 0x1FE9 then if
    c < 0x1FE8 then 0x342 else 0x306 else 0x304 else if c < 0x1FED then if c < 0x1FEC then if c < 0x1FEB then 0x300 else 0 else 0x314 else if c < 0x1FF2 then
    if c < 0x1FEE then 0x300 else 0 else 0x345 else if c < 0x1FFB then if c < 0x1FF8 then if c < 0x1FF7 then if c < 0x1FF6 then 0 else 0x342 else 0x345 else
    if c == 0x1FF9 then 0 else 0x300 else if c < 0x219A then if c == 0x1FFC then 0x345 else 0 else if c < 0x21AE then if c < 0x219C then 0x338 else 0 else
    0x338
  }

  opaque function SecondFrom21AF(c: uint32): uint32
  {
    if c < 0x2227 then if c < 0x220A then if c < 0x2204 then if c < 0x21D0 then if c < 0x21CD then 0 else 0x338 else 0 else if c < 0x2209 then if c < 0x2205
    then 0x338 else 0 else 0x338 else if c < 0x2224 then if c == 0x220C then 0x338 else 0 else if c == 0x2225 then 0 else 0x338 else if c < 0x2248 then if
    c < 0x2244 then if c == 0x2241 then 0x338 else 0 else if c < 0x2247 then if c < 0x2245 then 0x338 else 0 else 0x338 else if c < 0x2260 then if
    c == 0x2249 then 0x338 else 0 else if c == 0x2261 then 0 else 0x338
  }

  opaque function SecondFrom2263(c: uint32): uint32
  {
    if c < 0x228A then if c < 0x227A then if c < 0x2274 then if c < 0x2272 then if c < 0x226D then 0 else 0x338 else 0 else if c < 0x2278 then if c < 0x2276
    then 0x338 else 0 else 0x338 else if c < 0x2284 then if c < 0x2282 then if c < 0x2280 then 0 else 0x338 else 0 else if c < 0x2288 then if c < 0x2286 then
    0x338 else 0 else 0x338 else if c < 0x22EE then if c < 0x22E0 then if c < 0x22B0 then if c < 0x22AC then 0 else 0x338 else 0 else if c < 0x22EA then if
    c < 0x22E4 then 0x338 else 0 else 0x338 else if c < 0x304C then if c == 0x2ADC then 0x338 else 0 else if c == 0x304D then 0 else 0x3099
  }

  opaque function SecondFrom304F(c: uint32): uint32
  {
    if c < 0x305B then if c < 0x3055 then if c < 0x3052 then if c == 0x3050 then 0x3099 else 0 else if c == 0x3053 then 0 else 0x3099 else if c < 0x3058 then
    if c == 0x3056 then 0x3099 else 0 else if c == 0x3059 then 0 else 0x3099 else if c < 0x3061 then if c < 0x305E then if c == 0x305C then 0x3099 else 0
    else if c == 0x305F then 0 else 0x3099 else if c < 0x3065 then if c == 0x3062 then 0x3099 else 0 else if c == 0x3066 then 0 else 0x3099
  }

  opaque function SecondFrom3068(c: uint32): uint32
  {
    if c < 0x3079 then if c < 0x3073 then if c < 0x3070 then if c == 0x3069 then 0x3099 else 0 else if c < 0x3072 then if c < 0x3071 then 0x3099 else 0x309A
    else 0 else if c < 0x3076 then if c < 0x3075 then if c < 0x3074 then 0x3099 else 0x309A else 0 else if c < 0x3078 then if c < 0x3077 then 0x3099 else
    0x309A else 0 else if c < 0x3094 then if c < 0x307C then if c < 0x307B then if c < 0x307A then 0x3099 else 0x309A else 0 else if c < 0x307E then if
    c < 0x307D then 0x3099 else 0x309A else 0 else if c < 0x309F then if c < 0x309E then if c < 0x3095 then 0x3099 else 0 else 0x3099 else if c == 0x30AC
    then 0x3099 else 0
  }

  opaque function SecondFrom30AE(c: uint32): uint32
  {
    if c < 0x30BA then if c < 0x30B4 then if c < 0x30B1 then if c == 0x30AF then 0 else 0x3099 else if c == 0x30B2 then 0x3099 else 0 else if c < 0x30B7 then
    if c == 0x30B5 then 0 else 0x3099 else if c == 0x30B8 then 0x3099 else 0 else if c < 0x30C0 then if c < 0x30BD then if c == 0x30BB then 0 else 0x3099
    else if c == 0x30BE then 0x3099 else 0 else if c < 0x30C3 then if c == 0x30C1 then 0 else 0x3099 else if c == 0x30C5 then 0x3099 else 0
  }

  opaque function SecondFrom30C7(c: uint32): uint32
  {
    if c < 0x30D9 then if c < 0x30D3 then if c < 0x30D0 then if c < 0x30C9 then if c < 0x30C8 then 0x3099 else 0 else if c < 0x30CA then 0x3099 else 0 else
    if c < 0x30D2 then if c < 0x30D1 then 0x3099 else 0x309A else 0 else if c < 0x30D6 then if c < 0x30D5 then if c < 0x30D4 then 0x3099 else 0x309A else 0
    else if c < 0x30D8 then if c < 0x30D7 then 0x3099 else 0x309A else 0 else if c < 0x30F4 then if c < 0x30DC then if c < 0x30DB then if c < 0x30DA then
    0x3099 else 0x309A else 0 else if c < 0x30DE then if c < 0x30DD then 0x3099 else 0x309A else 0 else if c < 0x30FB then if c < 0x30F7 then if c < 0x30F5
    then 0x3099 else 0 else 0x3099 else if c == 0x30FE then 0x3099 else 0
  }

  opaque function SecondFromFB1D(c: uint32): uint32
  {
    if c < 0xFB30 then if c < 0xFB2B then if c < 0xFB20 then if c < 0xFB1F then if c < 0xFB1E then 0x5B4 else 0 else 0x5B7 else if c < 0xFB2A then 0 else
    0x5C1 else if c < 0xFB2E then if c == 0xFB2C then 0x5C1 else 0x5C2 else if c < 0xFB2F then 0x5B7 else 0x5B8 else if c < 0xFB3F then if c < 0xFB3D then if
    c == 0xFB37 then 0 else 0x5BC else if c < 0xFB3E then 0 else 0x5BC else if c < 0xFB43 then if c < 0xFB42 then if c < 0xFB40 then 0 else 0x5BC else 0 else
    if c < 0xFB45 then 0x5BC else 0
  }

  opaque function SecondFromFB46(c: uint32): uint32
  {
    if c < 0x1109C then if c < 0x105CA then if c < 0xFB4F then if c < 0xFB4C then if c < 0xFB4B then 0x5BC else 0x5B9 else 0x5BF else if c < 0x105C9 then 0
    else 0x307 else if c < 0x1109A then if c == 0x105E4 then 0x307 else 0 else if c < 0x1109B then 0x110BA else 0 else if c < 0x11130 then if c < 0x110AC
    then if c < 0x110AB then if c < 0x1109D then 0x110BA else 0 else 0x110BA else if c < 0x1112E then 0 else 0x11127 else if c < 0x1134D then if c < 0x1134C
    then if c < 0x1134B then 0 else 0x1133E else 0x11357 else if c < 0x11383 then 0 else 0x113C9
  }

  opaque function SecondFrom11384(c: uint32): uint32
  {
    if c < 0x113C8 then if c < 0x11391 then if c < 0x1138E then if c == 0x11385 then 0x113BB else 0 else if c < 0x1138F then 0x113C2 else 0 else if
    c < 0x113C6 then if c < 0x113C5 then if c < 0x11392 then 0x113C9 else 0 else 0x113C2 else if c < 0x113C7 then 0 else 0x113B8 else if c < 0x114BE then if
    c < 0x114BC then if c < 0x114BB then if c < 0x113C9 then 0x113C9 else 0 else 0x114BA else if c < 0x114BD then 0x114B0 else 0 else if c < 0x115BC then if
    c < 0x115BA then if c < 0x114BF then 0x114BD else 0 else 0x115AF else if c < 0x11938 then 0 else 0x11930
  }

  opaque function SecondFrom11939(c: uint32): uint32
  {
    if c < 0x1D160 then if c < 0x16128 then if c < 0x16123 then if c < 0x16122 then if c < 0x16121 then 0 else 0x1611E else 0x16129 else if c == 0x16125 then
    0x16120 else 0x1611F else if c < 0x16D6B then if c < 0x16D68 then if c < 0x16129 then 0x16120 else 0 else 0x16D67 else if c < 0x1D15E then 0 else 0x1D165
    else if c < 0x1D165 then if c < 0x1D163 then if c < 0x1D162 then if c < 0x1D161 then 0x1D16E else 0x1D16F else 0x1D170 else if c < 0x1D164 then 0x1D171
    else 0x1D172 else if c < 0x1D1BF then if c < 0x1D1BD then if c < 0x1D1BB then 0 else 0x1D165 else 0x1D16E else if c < 0x1D1C1 then 0x1D16F else 0
  }

  // The second character of it. 0: there is none.
  opaque function Second(c: uint32): uint32
  {
    if c < 0x1EA8 then if c < 0x4D0 then if c < 0x179 then if c < 0x116 then if c < 0xF1 then if c < 0xD7 then SecondFrom0000(c) else SecondFrom00D7(c) else
    SecondFrom00F1(c) else if c < 0x147 then SecondFrom0116(c) else SecondFrom0147(c) else if c < 0x345 then if c < 0x1FA then SecondFrom0179(c) else
    SecondFrom01FA(c) else if c < 0x408 then SecondFrom0345(c) else SecondFrom0408(c) else if c < 0x1B08 then if c < 0xCCB then if c < 0xA59 then if
    c < 0x6C1 then SecondFrom04D0(c) else SecondFrom06C1(c) else SecondFrom0A59(c) else if c < 0xF74 then SecondFrom0CCB(c) else SecondFrom0F74(c) else if
    c < 0x1E3E then if c < 0x1E0C then SecondFrom1B08(c) else SecondFrom1E0C(c) else if c < 0x1E78 then SecondFrom1E3E(c) else SecondFrom1E78(c) else if
    c < 0x2263 then if c < 0x1F77 then if c < 0x1F32 then if c < 0x1F0C then if c < 0x1EDA then SecondFrom1EA8(c) else SecondFrom1EDA(c) else
    SecondFrom1F0C(c) else if c < 0x1F59 then SecondFrom1F32(c) else SecondFrom1F59(c) else if c < 0x1FE3 then if c < 0x1FC7 then SecondFrom1F77(c) else
    SecondFrom1FC7(c) else if c < 0x21AF then SecondFrom1FE3(c) else SecondFrom21AF(c) else if c < 0xFB1D then if c < 0x30AE then if c < 0x3068 then if
    c < 0x304F then SecondFrom2263(c) else SecondFrom304F(c) else SecondFrom3068(c) else if c < 0x30C7 then SecondFrom30AE(c) else SecondFrom30C7(c) else if
    c < 0x11384 then if c < 0xFB46 then SecondFromFB1D(c) else SecondFromFB46(c) else if c < 0x11939 then SecondFrom11384(c) else SecondFrom11939(c)
  }

  opaque function With0300From0000(a: uint32): uint32
  {
    if a < 0x65 then if a < 0x50 then if a < 0x49 then if a < 0x45 then if a == 0x41 then 0xC0 else 0 else if a < 0x46 then 0xC8 else 0 else if a < 0x4E then
    if a < 0x4A then 0xCC else 0 else if a < 0x4F then 0x1F8 else 0xD2 else if a < 0x59 then if a < 0x57 then if a == 0x55 then 0xD9 else 0 else if a < 0x58
    then 0x1E80 else 0 else if a < 0x61 then if a < 0x5A then 0x1EF2 else 0 else if a < 0x62 then 0xE0 else 0 else if a < 0x77 then if a < 0x6F then if
    a < 0x6A then if a < 0x69 then if a < 0x66 then 0xE8 else 0 else 0xEC else if a < 0x6E then 0 else 0x1F9 else if a < 0x75 then if a < 0x70 then 0xF2 else
    0 else if a < 0x76 then 0xF9 else 0 else if a < 0xA9 then if a < 0x7A then if a < 0x79 then if a < 0x78 then 0x1E81 else 0 else 0x1EF3 else if a < 0xA8
    then 0 else 0x1FED else if a < 0xC3 then if a < 0xC2 then 0 else 0x1EA6 else if a < 0xCA then 0 else 0x1EC0
  }

  opaque function With0300From00CB(a: uint32): uint32
  {
    if a < 0x14C then if a < 0xF5 then if a < 0xE2 then if a < 0xDC then if a == 0xD4 then 0x1ED2 else 0 else if a < 0xDD then 0x1DB else 0 else if a < 0xEB
    then if a < 0xEA then if a < 0xE3 then 0x1EA7 else 0 else 0x1EC1 else if a < 0xF4 then 0 else 0x1ED3 else if a < 0x104 then if a < 0x102 then if
    a == 0xFC then 0x1DC else 0 else if a < 0x103 then 0x1EB0 else 0x1EB1 else if a < 0x113 then if a < 0x112 then 0 else 0x1E14 else if a < 0x114 then
    0x1E15 else 0 else if a < 0x391 then if a < 0x1A2 then if a < 0x1A0 then if a < 0x14E then if a < 0x14D then 0x1E50 else 0x1E51 else 0 else if a < 0x1A1
    then 0x1EDC else 0x1EDD else if a < 0x1B0 then if a < 0x1AF then 0 else 0x1EEA else if a < 0x1B1 then 0x1EEB else 0 else if a < 0x398 then if a < 0x396
    then if a < 0x395 then if a < 0x392 then 0x1FBA else 0 else 0x1FC8 else if a < 0x397 then 0 else 0x1FCA else if a < 0x39A then if a < 0x399 then 0 else
    0x1FDA else if a < 0x39F then 0 else 0x1FF8
  }

  opaque function With0300From03A0(a: uint32): uint32
  {
    if a < 0x3CB then if a < 0x3B8 then if a < 0x3B1 then if a < 0x3A9 then if a == 0x3A5 then 0x1FEA else 0 else if a < 0x3AA then 0x1FFA else 0 else if
    a < 0x3B6 then if a < 0x3B5 then if a < 0x3B2 then 0x1F70 else 0 else 0x1F72 else if a < 0x3B7 then 0 else 0x1F74 else if a < 0x3C5 then if a < 0x3BF
    then if a == 0x3B9 then 0x1F76 else 0 else if a < 0x3C0 then 0x1F78 else 0 else if a < 0x3C9 then if a < 0x3C6 then 0x1F7A else 0 else if a < 0x3CA then
    0x1F7C else 0x1FD2 else if a < 0x439 then if a < 0x419 then if a < 0x416 then if a < 0x415 then if a < 0x3CC then 0x1FE2 else 0 else 0x400 else if
    a < 0x418 then 0 else 0x40D else if a < 0x436 then if a < 0x435 then 0 else 0x450 else if a < 0x438 then 0 else 0x45D else if a < 0x1F09 then if
    a < 0x1F02 then if a < 0x1F01 then if a < 0x1F00 then 0 else 0x1F02 else 0x1F03 else if a < 0x1F08 then 0 else 0x1F0A else if a < 0x1F10 then if
    a < 0x1F0A then 0x1F0B else 0 else if a < 0x1F11 then 0x1F12 else 0x1F13
  }

  opaque function With0300From1F12(a: uint32): uint32
  {
    if a < 0x1F48 then if a < 0x1F30 then if a < 0x1F21 then if a < 0x1F1A then if a < 0x1F19 then if a < 0x1F18 then 0 else 0x1F1A else 0x1F1B else if
    a < 0x1F20 then 0 else 0x1F22 else if a < 0x1F29 then if a < 0x1F28 then if a < 0x1F22 then 0x1F23 else 0 else 0x1F2A else if a < 0x1F2A then 0x1F2B else
    0 else if a < 0x1F3A then if a < 0x1F38 then if a < 0x1F32 then if a < 0x1F31 then 0x1F32 else 0x1F33 else 0 else if a < 0x1F39 then 0x1F3A else 0x1F3B
    else if a < 0x1F41 then if a < 0x1F40 then 0 else 0x1F42 else if a < 0x1F42 then 0x1F43 else 0 else if a < 0x1F61 then if a < 0x1F52 then if a < 0x1F50
    then if a < 0x1F4A then if a < 0x1F49 then 0x1F4A else 0x1F4B else 0 else if a < 0x1F51 then 0x1F52 else 0x1F53 else if a < 0x1F5A then if a < 0x1F59
    then 0 else 0x1F5B else if a < 0x1F60 then 0 else 0x1F62 else if a < 0x1FBF then if a < 0x1F69 then if a < 0x1F68 then if a < 0x1F62 then 0x1F63 else 0
    else 0x1F6A else if a < 0x1F6A then 0x1F6B else 0 else if a < 0x1FFE then if a < 0x1FC0 then 0x1FCD else 0 else if a < 0x1FFF then 0x1FDD else 0
  }

  // What becomes one character with 0300 behind it.
  opaque function With0300(a: uint32): uint32
  {
    if a < 0x3A0 then if a < 0xCB then With0300From0000(a) else With0300From00CB(a) else if a < 0x1F12 then With0300From03A0(a) else With0300From1F12(a)
  }

  opaque function With0301From0000(a: uint32): uint32
  {
    if a < 0x58 then if a < 0x4C then if a < 0x46 then if a < 0x43 then if a == 0x41 then 0xC1 else 0 else if a < 0x45 then if a < 0x44 then 0x106 else 0
    else 0xC9 else if a < 0x49 then if a == 0x47 then 0x1F4 else 0 else if a < 0x4B then if a < 0x4A then 0xCD else 0 else 0x1E30 else if a < 0x52 then if
    a < 0x4F then if a < 0x4E then if a < 0x4D then 0x139 else 0x1E3E else 0x143 else if a < 0x51 then if a < 0x50 then 0xD3 else 0x1E54 else 0 else if
    a < 0x55 then if a < 0x54 then if a < 0x53 then 0x154 else 0x15A else 0 else if a < 0x57 then if a < 0x56 then 0xDA else 0 else 0x1E82 else if a < 0x69
    then if a < 0x63 then if a < 0x5B then if a < 0x5A then if a < 0x59 then 0 else 0xDD else 0x179 else if a == 0x61 then 0xE1 else 0 else if a < 0x66 then
    if a < 0x65 then if a < 0x64 then 0x107 else 0 else 0xE9 else if a == 0x67 then 0x1F5 else 0 else if a < 0x6F then if a < 0x6C then if a < 0x6B then if
    a < 0x6A then 0xED else 0 else 0x1E31 else if a < 0x6E then if a < 0x6D then 0x13A else 0x1E3F else 0x144 else if a < 0x72 then if a < 0x71 then if
    a < 0x70 then 0xF3 else 0x1E55 else 0 else if a < 0x74 then if a < 0x73 then 0x155 else 0x15B else 0
  }

  opaque function With0301From0075(a: uint32): uint32
  {
    if a < 0xC6 then if a < 0x7B then if a < 0x78 then if a < 0x77 then if a < 0x76 then 0xFA else 0 else 0x1E83 else if a < 0x7A then if a < 0x79 then 0
    else 0xFD else 0x17A else if a < 0xC2 then if a == 0xA8 then 0x385 else 0 else if a < 0xC5 then if a < 0xC3 then 0x1EA4 else 0 else 0x1FA else if
    a < 0xD0 then if a < 0xCA then if a < 0xC8 then if a < 0xC7 then 0x1FC else 0x1E08 else 0 else if a < 0xCF then if a < 0xCB then 0x1EBE else 0 else
    0x1E2E else if a < 0xD6 then if a < 0xD5 then if a < 0xD4 then 0 else 0x1ED0 else 0x1E4C else if a == 0xD8 then 0x1FE else 0
  }

  opaque function With0301From00DC(a: uint32): uint32
  {
    if a < 0xF5 then if a < 0xE8 then if a < 0xE5 then if a < 0xE2 then if a < 0xDD then 0x1D7 else 0 else if a < 0xE3 then 0x1EA5 else 0 else if a < 0xE7
    then if a < 0xE6 then 0x1FB else 0x1FD else 0x1E09 else if a < 0xEF then if a == 0xEA then 0x1EBF else 0 else if a < 0xF4 then if a < 0xF0 then 0x1E2F
    else 0 else 0x1ED1 else if a < 0x102 then if a < 0xF9 then if a < 0xF8 then if a < 0xF6 then 0x1E4D else 0 else 0x1FF else if a == 0xFC then 0x1D8 else 0
    else if a < 0x112 then if a < 0x104 then if a < 0x103 then 0x1EAE else 0x1EAF else 0 else if a < 0x114 then if a < 0x113 then 0x1E16 else 0x1E17 else 0
  }

  opaque function With0301From014C(a: uint32): uint32
  {
    if a < 0x3A9 then if a < 0x391 then if a < 0x1A0 then if a < 0x168 then if a < 0x14E then if a < 0x14D then 0x1E52 else 0x1E53 else 0 else if a < 0x16A
    then if a < 0x169 then 0x1E78 else 0x1E79 else 0 else if a < 0x1AF then if a < 0x1A2 then if a < 0x1A1 then 0x1EDA else 0x1EDB else 0 else if a < 0x1B1
    then if a < 0x1B0 then 0x1EE8 else 0x1EE9 else 0 else if a < 0x399 then if a < 0x396 then if a < 0x395 then if a < 0x392 then 0x386 else 0 else 0x388
    else if a == 0x397 then 0x389 else 0 else if a < 0x3A0 then if a < 0x39F then if a < 0x39A then 0x38A else 0 else 0x38C else if a == 0x3A5 then 0x38E
    else 0 else if a < 0x3C5 then if a < 0x3B7 then if a < 0x3B2 then if a < 0x3B1 then if a < 0x3AA then 0x38F else 0 else 0x3AC else if a == 0x3B5 then
    0x3AD else 0 else if a < 0x3BA then if a < 0x3B9 then if a < 0x3B8 then 0x3AE else 0 else 0x3AF else if a == 0x3BF then 0x3CC else 0 else if a < 0x3D2
    then if a < 0x3CA then if a < 0x3C9 then if a < 0x3C6 then 0x3CD else 0 else 0x3CE else if a < 0x3CC then if a < 0x3CB then 0x390 else 0x3B0 else 0 else
    if a < 0x414 then if a < 0x413 then if a < 0x3D3 then 0x3D3 else 0 else 0x403 else if a == 0x41A then 0x40C else 0
  }

  opaque function With0301From0433(a: uint32): uint32
  {
    if a < 0x1F12 then if a < 0x1F02 then if a < 0x43B then if a < 0x43A then if a < 0x434 then 0x453 else 0 else 0x45C else if a < 0x1F01 then if a < 0x1F00
    then 0 else 0x1F04 else 0x1F05 else if a < 0x1F0A then if a < 0x1F09 then if a < 0x1F08 then 0 else 0x1F0C else 0x1F0D else if a < 0x1F11 then if
    a < 0x1F10 then 0 else 0x1F14 else 0x1F15 else if a < 0x1F22 then if a < 0x1F1A then if a < 0x1F19 then if a < 0x1F18 then 0 else 0x1F1C else 0x1F1D else
    if a < 0x1F21 then if a < 0x1F20 then 0 else 0x1F24 else 0x1F25 else if a < 0x1F2A then if a < 0x1F29 then if a < 0x1F28 then 0 else 0x1F2C else 0x1F2D
    else if a < 0x1F31 then if a < 0x1F30 then 0 else 0x1F34 else 0x1F35
  }

  opaque function With0301From1F32(a: uint32): uint32
  {
    if a < 0x1F59 then if a < 0x1F48 then if a < 0x1F40 then if a < 0x1F39 then if a < 0x1F38 then 0 else 0x1F3C else if a < 0x1F3A then 0x1F3D else 0 else
    if a < 0x1F42 then if a < 0x1F41 then 0x1F44 else 0x1F45 else 0 else if a < 0x1F50 then if a < 0x1F4A then if a < 0x1F49 then 0x1F4C else 0x1F4D else 0
    else if a < 0x1F52 then if a < 0x1F51 then 0x1F54 else 0x1F55 else 0 else if a < 0x1F69 then if a < 0x1F61 then if a < 0x1F60 then if a < 0x1F5A then
    0x1F5D else 0 else 0x1F64 else if a < 0x1F68 then if a < 0x1F62 then 0x1F65 else 0 else 0x1F6C else if a < 0x1FC0 then if a < 0x1FBF then if a < 0x1F6A
    then 0x1F6D else 0 else 0x1FCE else if a == 0x1FFE then 0x1FDE else 0
  }

  // What becomes one character with 0301 behind it.
  opaque function With0301(a: uint32): uint32
  {
    if a < 0x14C then if a < 0xDC then if a < 0x75 then With0301From0000(a) else With0301From0075(a) else With0301From00DC(a) else if a < 0x1F32 then if
    a < 0x433 then With0301From014C(a) else With0301From0433(a) else With0301From1F32(a)
  }

  opaque function With0302From0000(a: uint32): uint32
  {
    if a < 0x53 then if a < 0x47 then if a < 0x44 then if a < 0x42 then if a < 0x41 then 0 else 0xC2 else if a < 0x43 then 0 else 0x108 else if a == 0x45
    then 0xCA else 0 else if a < 0x4B then if a < 0x49 then if a < 0x48 then 0x11C else 0x124 else if a < 0x4A then 0xCE else 0x134 else if a == 0x4F then
    0xD4 else 0 else if a < 0x5A then if a < 0x57 then if a < 0x55 then if a < 0x54 then 0x15C else 0 else if a < 0x56 then 0xDB else 0 else if a < 0x59 then
    if a < 0x58 then 0x174 else 0 else 0x176 else if a < 0x62 then if a < 0x61 then if a < 0x5B then 0x1E90 else 0 else 0xE2 else if a == 0x63 then 0x109
    else 0
  }

  opaque function With0302From0065(a: uint32): uint32
  {
    if a < 0x78 then if a < 0x6F then if a < 0x69 then if a < 0x67 then if a < 0x66 then 0xEA else 0 else if a < 0x68 then 0x11D else 0x125 else if a < 0x6B
    then if a < 0x6A then 0xEE else 0x135 else 0 else if a < 0x75 then if a < 0x73 then if a < 0x70 then 0xF4 else 0 else if a < 0x74 then 0x15D else 0 else
    if a < 0x77 then if a < 0x76 then 0xFB else 0 else 0x175 else if a < 0x1EB8 then if a < 0x1EA0 then if a < 0x7A then if a < 0x79 then 0 else 0x177 else
    if a < 0x7B then 0x1E91 else 0 else if a < 0x1EA2 then if a < 0x1EA1 then 0x1EAC else 0x1EAD else 0 else if a < 0x1ECC then if a < 0x1EBA then if
    a < 0x1EB9 then 0x1EC6 else 0x1EC7 else 0 else if a < 0x1ECE then if a < 0x1ECD then 0x1ED8 else 0x1ED9 else 0
  }

  // What becomes one character with 0302 behind it.
  opaque function With0302(a: uint32): uint32
  {
    if a < 0x65 then With0302From0000(a) else With0302From0065(a)
  }

  opaque function With0303From0000(a: uint32): uint32
  {
    if a < 0x59 then if a < 0x4E then if a < 0x46 then if a < 0x42 then if a < 0x41 then 0 else 0xC3 else if a < 0x45 then 0 else 0x1EBC else if a == 0x49
    then 0x128 else 0 else if a < 0x55 then if a < 0x50 then if a < 0x4F then 0xD1 else 0xD5 else 0 else if a < 0x57 then if a < 0x56 then 0x168 else 0x1E7C
    else 0 else if a < 0x69 then if a < 0x62 then if a < 0x61 then if a < 0x5A then 0x1EF8 else 0 else 0xE3 else if a == 0x65 then 0x1EBD else 0 else if
    a < 0x6F then if a < 0x6E then if a < 0x6A then 0x129 else 0 else 0xF1 else if a < 0x75 then if a < 0x70 then 0xF5 else 0 else 0x169
  }

  opaque function With0303From0076(a: uint32): uint32
  {
    if a < 0xEB then if a < 0xCB then if a < 0xC2 then if a < 0x79 then if a < 0x77 then 0x1E7D else 0 else if a < 0x7A then 0x1EF9 else 0 else if a < 0xCA
    then if a < 0xC3 then 0x1EAA else 0 else 0x1EC4 else if a < 0xE2 then if a == 0xD4 then 0x1ED6 else 0 else if a < 0xEA then if a < 0xE3 then 0x1EAB else
    0 else 0x1EC5 else if a < 0x1A0 then if a < 0x102 then if a == 0xF4 then 0x1ED7 else 0 else if a < 0x104 then if a < 0x103 then 0x1EB4 else 0x1EB5 else 0
    else if a < 0x1AF then if a < 0x1A2 then if a < 0x1A1 then 0x1EE0 else 0x1EE1 else 0 else if a < 0x1B1 then if a < 0x1B0 then 0x1EEE else 0x1EEF else 0
  }

  // What becomes one character with 0303 behind it.
  opaque function With0303(a: uint32): uint32
  {
    if a < 0x76 then With0303From0000(a) else With0303From0076(a)
  }

  opaque function With0304From0000(a: uint32): uint32
  {
    if a < 0x69 then if a < 0x55 then if a < 0x48 then if a < 0x45 then if a == 0x41 then 0x100 else 0 else if a < 0x47 then if a < 0x46 then 0x112 else 0
    else 0x1E20 else if a < 0x4F then if a == 0x49 then 0x12A else 0 else if a < 0x50 then 0x14C else 0 else if a < 0x62 then if a < 0x5A then if a < 0x59
    then if a < 0x56 then 0x16A else 0 else 0x232 else if a < 0x61 then 0 else 0x101 else if a < 0x67 then if a == 0x65 then 0x113 else 0 else if a < 0x68
    then 0x1E21 else 0 else if a < 0xC6 then if a < 0x76 then if a < 0x70 then if a < 0x6F then if a < 0x6A then 0x12B else 0 else 0x14D else if a < 0x75
    then 0 else 0x16B else if a < 0xC4 then if a == 0x79 then 0x233 else 0 else if a < 0xC5 then 0x1DE else 0 else if a < 0xDC then if a < 0xD6 then if
    a < 0xD5 then if a < 0xC7 then 0x1E2 else 0 else 0x22C else if a < 0xD7 then 0x22A else 0 else if a < 0xE5 then if a < 0xE4 then if a < 0xDD then 0x1D5
    else 0 else 0x1DF else if a < 0xE6 then 0 else 0x1E3
  }

  opaque function With0304From00E7(a: uint32): uint32
  {
    if a < 0x3B1 then if a < 0x228 then if a < 0x1EA then if a < 0xF7 then if a < 0xF6 then if a < 0xF5 then 0 else 0x22D else 0x22B else if a == 0xFC then
    0x1D6 else 0 else if a < 0x226 then if a < 0x1EC then if a < 0x1EB then 0x1EC else 0x1ED else 0 else if a < 0x227 then 0x1E0 else 0x1E1 else if a < 0x392
    then if a < 0x230 then if a < 0x22F then if a < 0x22E then 0 else 0x230 else 0x231 else if a < 0x391 then 0 else 0x1FB9 else if a < 0x3A5 then if
    a == 0x399 then 0x1FD9 else 0 else if a < 0x3A6 then 0x1FE9 else 0 else if a < 0x438 then if a < 0x3C6 then if a < 0x3BA then if a < 0x3B9 then if
    a < 0x3B2 then 0x1FB1 else 0 else 0x1FD1 else if a < 0x3C5 then 0 else 0x1FE1 else if a < 0x423 then if a == 0x418 then 0x4E2 else 0 else if a < 0x424
    then 0x4EE else 0 else if a < 0x1E37 then if a < 0x444 then if a < 0x443 then if a < 0x439 then 0x4E3 else 0 else 0x4EF else if a < 0x1E36 then 0 else
    0x1E38 else if a < 0x1E5B then if a < 0x1E5A then if a < 0x1E38 then 0x1E39 else 0 else 0x1E5C else if a < 0x1E5C then 0x1E5D else 0
  }

  // What becomes one character with 0304 behind it.
  opaque function With0304(a: uint32): uint32
  {
    if a < 0xE7 then With0304From0000(a) else With0304From00E7(a)
  }

  opaque function With0306From0000(a: uint32): uint32
  {
    if a < 0x65 then if a < 0x4A then if a < 0x46 then if a < 0x42 then if a < 0x41 then 0 else 0x102 else if a < 0x45 then 0 else 0x114 else if a < 0x48
    then if a < 0x47 then 0 else 0x11E else if a < 0x49 then 0 else 0x12C else if a < 0x56 then if a < 0x50 then if a < 0x4F then 0 else 0x14E else if
    a < 0x55 then 0 else 0x16C else if a == 0x61 then 0x103 else 0 else if a < 0x75 then if a < 0x69 then if a < 0x67 then if a < 0x66 then 0x115 else 0 else
    if a < 0x68 then 0x11F else 0 else if a < 0x6F then if a < 0x6A then 0x12D else 0 else if a < 0x70 then 0x14F else 0 else if a < 0x22A then if a < 0x228
    then if a < 0x76 then 0x16D else 0 else if a < 0x229 then 0x1E1C else 0x1E1D else if a == 0x391 then 0x1FB8 else 0
  }

  opaque function With0306From0399(a: uint32): uint32
  {
    if a < 0x419 then if a < 0x3C5 then if a < 0x3B1 then if a < 0x3A5 then if a < 0x39A then 0x1FD8 else 0 else if a < 0x3A6 then 0x1FE8 else 0 else if
    a < 0x3B9 then if a < 0x3B2 then 0x1FB0 else 0 else if a < 0x3BA then 0x1FD0 else 0 else if a < 0x415 then if a < 0x410 then if a < 0x3C6 then 0x1FE0
    else 0 else if a < 0x411 then 0x4D0 else 0 else if a < 0x417 then if a < 0x416 then 0x4D6 else 0x4C1 else if a < 0x418 then 0 else 0x419 else if
    a < 0x438 then if a < 0x431 then if a < 0x424 then if a < 0x423 then 0 else 0x40E else if a < 0x430 then 0 else 0x4D1 else if a < 0x436 then if a < 0x435
    then 0 else 0x4D7 else if a < 0x437 then 0x4C2 else 0 else if a < 0x1EA0 then if a < 0x443 then if a < 0x439 then 0x439 else 0 else if a < 0x444 then
    0x45E else 0 else if a < 0x1EA2 then if a < 0x1EA1 then 0x1EB6 else 0x1EB7 else 0
  }

  // What becomes one character with 0306 behind it.
  opaque function With0306(a: uint32): uint32
  {
    if a < 0x399 then With0306From0000(a) else With0306From0399(a)
  }

  opaque function With0307From0000(a: uint32): uint32
  {
    if a < 0x52 then if a < 0x48 then if a < 0x44 then if a < 0x42 then if a < 0x41 then 0 else 0x226 else if a < 0x43 then 0x1E02 else 0x10A else if
    a < 0x46 then if a < 0x45 then 0x1E0A else 0x116 else if a < 0x47 then 0x1E1E else 0x120 else if a < 0x4E then if a < 0x4A then if a < 0x49 then 0x1E22
    else 0x130 else if a < 0x4D then 0 else 0x1E40 else if a < 0x50 then if a < 0x4F then 0x1E44 else 0x22E else if a < 0x51 then 0x1E56 else 0 else if
    a < 0x5B then if a < 0x57 then if a < 0x54 then if a < 0x53 then 0x1E58 else 0x1E60 else if a < 0x55 then 0x1E6A else 0 else if a < 0x59 then if a < 0x58
    then 0x1E86 else 0x1E8A else if a < 0x5A then 0x1E8E else 0x17B else if a < 0x64 then if a < 0x62 then if a < 0x61 then 0 else 0x227 else if a < 0x63
    then 0x1E03 else 0x10B else if a < 0x66 then if a < 0x65 then 0x1E0B else 0x117 else 0x1E1F
  }

  opaque function With0307From0067(a: uint32): uint32
  {
    if a < 0x7B then if a < 0x72 then if a < 0x6E then if a < 0x69 then if a < 0x68 then 0x121 else 0x1E23 else if a < 0x6D then 0 else 0x1E41 else if
    a < 0x70 then if a < 0x6F then 0x1E45 else 0x22F else if a < 0x71 then 0x1E57 else 0 else if a < 0x77 then if a < 0x74 then if a < 0x73 then 0x1E59 else
    0x1E61 else if a < 0x75 then 0x1E6B else 0 else if a < 0x79 then if a < 0x78 then 0x1E87 else 0x1E8B else if a < 0x7A then 0x1E8F else 0x17C else if
    a < 0x180 then if a < 0x160 then if a < 0x15B then if a < 0x15A then 0 else 0x1E64 else if a < 0x15C then 0x1E65 else 0 else if a < 0x162 then if
    a < 0x161 then 0x1E66 else 0x1E67 else if a < 0x17F then 0 else 0x1E9B else if a < 0x105D2 then if a < 0x1E63 then if a < 0x1E62 then 0 else 0x1E68 else
    if a < 0x1E64 then 0x1E69 else 0 else if a < 0x105DA then if a < 0x105D3 then 0x105C9 else 0 else if a < 0x105DB then 0x105E4 else 0
  }

  // What becomes one character with 0307 behind it.
  opaque function With0307(a: uint32): uint32
  {
    if a < 0x67 then With0307From0000(a) else With0307From0067(a)
  }

  opaque function With0308From0000(a: uint32): uint32
  {
    if a < 0x6F then if a < 0x57 then if a < 0x49 then if a < 0x45 then if a == 0x41 then 0xC4 else 0 else if a < 0x48 then if a < 0x46 then 0xCB else 0 else
    0x1E26 else if a < 0x50 then if a < 0x4F then if a < 0x4A then 0xCF else 0 else 0xD6 else if a == 0x55 then 0xDC else 0 else if a < 0x65 then if a < 0x5A
    then if a < 0x59 then if a < 0x58 then 0x1E84 else 0x1E8C else 0x178 else if a == 0x61 then 0xE4 else 0 else if a < 0x69 then if a < 0x68 then if
    a < 0x66 then 0xEB else 0 else 0x1E27 else if a < 0x6A then 0xEF else 0 else if a < 0xF6 then if a < 0x78 then if a < 0x75 then if a < 0x74 then if
    a < 0x70 then 0xF6 else 0 else 0x1E97 else if a < 0x77 then if a < 0x76 then 0xFC else 0 else 0x1E85 else if a < 0xD5 then if a < 0x7A then if a < 0x79
    then 0x1E8D else 0xFF else 0 else if a < 0xF5 then if a < 0xD6 then 0x1E4E else 0 else 0x1E4F else if a < 0x3A5 then if a < 0x16C then if a < 0x16B then
    if a < 0x16A then 0 else 0x1E7A else 0x1E7B else if a == 0x399 then 0x3AA else 0 else if a < 0x3BA then if a < 0x3B9 then if a < 0x3A6 then 0x3AB else 0
    else 0x3CA else if a < 0x3C5 then 0 else 0x3CB
  }

  opaque function With0308From03C6(a: uint32): uint32
  {
    if a < 0x435 then if a < 0x41E then if a < 0x411 then if a < 0x406 then if a == 0x3D2 then 0x3D4 else 0 else if a < 0x410 then if a < 0x407 then 0x407
    else 0 else 0x4D2 else if a < 0x417 then if a < 0x416 then if a < 0x415 then 0 else 0x401 else 0x4DC else if a < 0x419 then if a < 0x418 then 0x4DE else
    0x4E4 else 0 else if a < 0x42B then if a < 0x424 then if a < 0x423 then if a < 0x41F then 0x4E6 else 0 else 0x4F0 else if a == 0x427 then 0x4F4 else 0
    else if a < 0x42E then if a < 0x42D then if a < 0x42C then 0x4F8 else 0 else 0x4EC else if a == 0x430 then 0x4D3 else 0 else if a < 0x44C then if
    a < 0x43F then if a < 0x438 then if a < 0x437 then if a < 0x436 then 0x451 else 0x4DD else 0x4DF else if a < 0x43E then if a < 0x439 then 0x4E5 else 0
    else 0x4E7 else if a < 0x447 then if a == 0x443 then 0x4F1 else 0 else if a < 0x44B then if a < 0x448 then 0x4F5 else 0 else 0x4F9 else if a < 0x4D9 then
    if a < 0x456 then if a == 0x44D then 0x4ED else 0 else if a < 0x4D8 then if a < 0x457 then 0x457 else 0 else 0x4DA else if a < 0x4E9 then if a < 0x4E8
    then if a < 0x4DA then 0x4DB else 0 else 0x4EA else if a < 0x4EA then 0x4EB else 0
  }

  // What becomes one character with 0308 behind it.
  opaque function With0308(a: uint32): uint32
  {
    if a < 0x3C6 then With0308From0000(a) else With0308From03C6(a)
  }

  // What becomes one character with 0309 behind it.
  opaque function With0309(a: uint32): uint32
  {
    if a < 0x79 then if a < 0x5A then if a < 0x4A then if a < 0x45 then if a == 0x41 then 0x1EA2 else 0 else if a < 0x49 then if a < 0x46 then 0x1EBA else 0
    else 0x1EC8 else if a < 0x55 then if a == 0x4F then 0x1ECE else 0 else if a < 0x59 then if a < 0x56 then 0x1EE6 else 0 else 0x1EF6 else if a < 0x6A then
    if a < 0x65 then if a == 0x61 then 0x1EA3 else 0 else if a < 0x69 then if a < 0x66 then 0x1EBB else 0 else 0x1EC9 else if a < 0x75 then if a == 0x6F then
    0x1ECF else 0 else if a < 0x76 then 0x1EE7 else 0 else if a < 0xF4 then if a < 0xD4 then if a < 0xC3 then if a < 0xC2 then if a < 0x7A then 0x1EF7 else 0
    else 0x1EA8 else if a == 0xCA then 0x1EC2 else 0 else if a < 0xE3 then if a < 0xE2 then if a < 0xD5 then 0x1ED4 else 0 else 0x1EA9 else if a == 0xEA then
    0x1EC3 else 0 else if a < 0x1A1 then if a < 0x103 then if a < 0x102 then if a < 0xF5 then 0x1ED5 else 0 else 0x1EB2 else if a < 0x1A0 then if a < 0x104
    then 0x1EB3 else 0 else 0x1EDE else if a < 0x1B0 then if a < 0x1AF then if a < 0x1A2 then 0x1EDF else 0 else 0x1EEC else if a < 0x1B1 then 0x1EED else 0
  }

  // What becomes one character with 030A behind it.
  opaque function With030A(a: uint32): uint32
  {
    if a < 0x75 then if a < 0x56 then if a < 0x42 then if a < 0x41 then 0 else 0xC5 else if a < 0x55 then 0 else 0x16E else if a == 0x61 then 0xE5 else 0
    else if a < 0x78 then if a < 0x77 then if a < 0x76 then 0x16F else 0 else 0x1E98 else if a == 0x79 then 0x1E99 else 0
  }

  // What becomes one character with 030B behind it.
  opaque function With030B(a: uint32): uint32
  {
    if a < 0x75 then if a < 0x56 then if a < 0x50 then if a < 0x4F then 0 else 0x150 else if a < 0x55 then 0 else 0x170 else if a == 0x6F then 0x151 else 0
    else if a < 0x424 then if a < 0x423 then if a < 0x76 then 0x171 else 0 else 0x4F2 else if a == 0x443 then 0x4F3 else 0
  }

  opaque function With030CFrom0000(a: uint32): uint32
  {
    if a < 0x4E then if a < 0x47 then if a < 0x44 then if a < 0x42 then if a < 0x41 then 0 else 0x1CD else if a < 0x43 then 0 else 0x10C else if a < 0x46
    then if a < 0x45 then 0x10E else 0x11A else 0 else if a < 0x4B then if a < 0x49 then if a < 0x48 then 0x1E6 else 0x21E else if a < 0x4A then 0x1CF else 0
    else if a < 0x4D then if a < 0x4C then 0x1E8 else 0x13D else 0 else if a < 0x56 then if a < 0x53 then if a < 0x50 then if a < 0x4F then 0x147 else 0x1D1
    else if a < 0x52 then 0 else 0x158 else if a < 0x55 then if a < 0x54 then 0x160 else 0x164 else 0x1D3 else if a < 0x61 then if a == 0x5A then 0x17D else
    0 else if a < 0x63 then if a < 0x62 then 0x1CE else 0 else 0x10D
  }

  opaque function With030CFrom0064(a: uint32): uint32
  {
    if a < 0x73 then if a < 0x6B then if a < 0x68 then if a < 0x66 then if a < 0x65 then 0x10F else 0x11B else if a < 0x67 then 0 else 0x1E7 else if a < 0x6A
    then if a < 0x69 then 0x21F else 0x1D0 else 0x1F0 else if a < 0x6F then if a < 0x6D then if a < 0x6C then 0x1E9 else 0x13E else if a < 0x6E then 0 else
    0x148 else if a < 0x72 then if a < 0x70 then 0x1D2 else 0 else 0x159 else if a < 0xDD then if a < 0x7A then if a < 0x75 then if a < 0x74 then 0x161 else
    0x165 else if a < 0x76 then 0x1D4 else 0 else if a < 0xDC then if a < 0x7B then 0x17E else 0 else 0x1D9 else if a < 0x1B8 then if a < 0xFD then if
    a < 0xFC then 0 else 0x1DA else if a < 0x1B7 then 0 else 0x1EE else if a == 0x292 then 0x1EF else 0
  }

  // What becomes one character with 030C behind it.
  opaque function With030C(a: uint32): uint32
  {
    if a < 0x64 then With030CFrom0000(a) else With030CFrom0064(a)
  }

  // What becomes one character with 030F behind it.
  opaque function With030F(a: uint32): uint32
  {
    if a < 0x62 then if a < 0x4F then if a < 0x46 then if a < 0x42 then if a < 0x41 then 0 else 0x200 else if a < 0x45 then 0 else 0x204 else if a == 0x49
    then 0x208 else 0 else if a < 0x55 then if a < 0x52 then if a < 0x50 then 0x20C else 0 else if a < 0x53 then 0x210 else 0 else if a < 0x61 then if
    a < 0x56 then 0x214 else 0 else 0x201 else if a < 0x72 then if a < 0x6A then if a < 0x66 then if a < 0x65 then 0 else 0x205 else if a < 0x69 then 0 else
    0x209 else if a == 0x6F then 0x20D else 0 else if a < 0x474 then if a < 0x75 then if a < 0x73 then 0x211 else 0 else if a < 0x76 then 0x215 else 0 else
    if a < 0x476 then if a < 0x475 then 0x476 else 0x477 else 0
  }

  // What becomes one character with 0311 behind it.
  opaque function With0311(a: uint32): uint32
  {
    if a < 0x61 then if a < 0x4F then if a < 0x46 then if a < 0x42 then if a < 0x41 then 0 else 0x202 else if a < 0x45 then 0 else 0x206 else if a == 0x49
    then 0x20A else 0 else if a < 0x53 then if a < 0x52 then if a < 0x50 then 0x20E else 0 else 0x212 else if a == 0x55 then 0x216 else 0 else if a < 0x6F
    then if a < 0x66 then if a < 0x65 then if a < 0x62 then 0x203 else 0 else 0x207 else if a == 0x69 then 0x20B else 0 else if a < 0x73 then if a < 0x72
    then if a < 0x70 then 0x20F else 0 else 0x213 else if a == 0x75 then 0x217 else 0
  }

  // What becomes one character with 0313 behind it.
  opaque function With0313(a: uint32): uint32
  {
    if a < 0x3B5 then if a < 0x39A then if a < 0x396 then if a < 0x392 then if a < 0x391 then 0 else 0x1F08 else if a < 0x395 then 0 else 0x1F18 else if
    a < 0x398 then if a < 0x397 then 0 else 0x1F28 else if a < 0x399 then 0 else 0x1F38 else if a < 0x3AA then if a < 0x3A0 then if a < 0x39F then 0 else
    0x1F48 else if a < 0x3A9 then 0 else 0x1F68 else if a == 0x3B1 then 0x1F00 else 0 else if a < 0x3C0 then if a < 0x3B9 then if a < 0x3B7 then if a < 0x3B6
    then 0x1F10 else 0 else if a < 0x3B8 then 0x1F20 else 0 else if a < 0x3BF then if a < 0x3BA then 0x1F30 else 0 else 0x1F40 else if a < 0x3C6 then if
    a < 0x3C2 then if a < 0x3C1 then 0 else 0x1FE4 else if a < 0x3C5 then 0 else 0x1F50 else if a == 0x3C9 then 0x1F60 else 0
  }

  // What becomes one character with 0314 behind it.
  opaque function With0314(a: uint32): uint32
  {
    if a < 0x3B1 then if a < 0x39F then if a < 0x397 then if a < 0x395 then if a == 0x391 then 0x1F09 else 0 else if a < 0x396 then 0x1F19 else 0 else if
    a < 0x399 then if a < 0x398 then 0x1F29 else 0 else if a < 0x39A then 0x1F39 else 0 else if a < 0x3A5 then if a < 0x3A1 then if a < 0x3A0 then 0x1F49
    else 0 else if a < 0x3A2 then 0x1FEC else 0 else if a < 0x3A9 then if a < 0x3A6 then 0x1F59 else 0 else if a < 0x3AA then 0x1F69 else 0 else if a < 0x3BF
    then if a < 0x3B7 then if a < 0x3B5 then if a < 0x3B2 then 0x1F01 else 0 else if a < 0x3B6 then 0x1F11 else 0 else if a < 0x3B9 then if a < 0x3B8 then
    0x1F21 else 0 else if a < 0x3BA then 0x1F31 else 0 else if a < 0x3C5 then if a < 0x3C1 then if a < 0x3C0 then 0x1F41 else 0 else if a < 0x3C2 then 0x1FE5
    else 0 else if a < 0x3C9 then if a < 0x3C6 then 0x1F51 else 0 else if a < 0x3CA then 0x1F61 else 0
  }

  // What becomes one character with 031B behind it.
  opaque function With031B(a: uint32): uint32
  {
    if a < 0x6F then if a < 0x55 then if a == 0x4F then 0x1A0 else 0 else if a < 0x56 then 0x1AF else 0 else if a < 0x75 then if a < 0x70 then 0x1A1 else 0
    else if a < 0x76 then 0x1B0 else 0
  }

  opaque function With0323From0000(a: uint32): uint32
  {
    if a < 0x4F then if a < 0x48 then if a < 0x44 then if a < 0x42 then if a < 0x41 then 0 else 0x1EA0 else if a < 0x43 then 0x1E04 else 0 else if a < 0x46
    then if a < 0x45 then 0x1E0C else 0x1EB8 else 0 else if a < 0x4C then if a < 0x4A then if a < 0x49 then 0x1E24 else 0x1ECA else if a < 0x4B then 0 else
    0x1E32 else if a < 0x4E then if a < 0x4D then 0x1E36 else 0x1E42 else 0x1E46 else if a < 0x57 then if a < 0x54 then if a < 0x52 then if a < 0x50 then
    0x1ECC else 0 else if a < 0x53 then 0x1E5A else 0x1E62 else if a < 0x56 then if a < 0x55 then 0x1E6C else 0x1EE4 else 0x1E7E else if a < 0x5B then if
    a < 0x59 then if a < 0x58 then 0x1E88 else 0 else if a < 0x5A then 0x1EF4 else 0x1E92 else if a < 0x62 then if a < 0x61 then 0 else 0x1EA1 else 0x1E05
  }

  opaque function With0323From0063(a: uint32): uint32
  {
    if a < 0x74 then if a < 0x6C then if a < 0x68 then if a < 0x65 then if a < 0x64 then 0 else 0x1E0D else if a < 0x66 then 0x1EB9 else 0 else if a < 0x6A
    then if a < 0x69 then 0x1E25 else 0x1ECB else if a < 0x6B then 0 else 0x1E33 else if a < 0x70 then if a < 0x6E then if a < 0x6D then 0x1E37 else 0x1E43
    else if a < 0x6F then 0x1E47 else 0x1ECD else if a < 0x73 then if a < 0x72 then 0 else 0x1E5B else 0x1E63 else if a < 0x7B then if a < 0x78 then if
    a < 0x76 then if a < 0x75 then 0x1E6D else 0x1EE5 else if a < 0x77 then 0x1E7F else 0x1E89 else if a < 0x7A then if a < 0x79 then 0 else 0x1EF5 else
    0x1E93 else if a < 0x1AF then if a < 0x1A1 then if a < 0x1A0 then 0 else 0x1EE2 else if a < 0x1A2 then 0x1EE3 else 0 else if a < 0x1B1 then if a < 0x1B0
    then 0x1EF0 else 0x1EF1 else 0
  }

  // What becomes one character with 0323 behind it.
  opaque function With0323(a: uint32): uint32
  {
    if a < 0x63 then With0323From0000(a) else With0323From0063(a)
  }

  // What becomes one character with 0324 behind it.
  opaque function With0324(a: uint32): uint32
  {
    if a < 0x75 then if a == 0x55 then 0x1E72 else 0 else if a < 0x76 then 0x1E73 else 0
  }

  // What becomes one character with 0325 behind it.
  opaque function With0325(a: uint32): uint32
  {
    if a < 0x61 then if a == 0x41 then 0x1E00 else 0 else if a < 0x62 then 0x1E01 else 0
  }

  // What becomes one character with 0326 behind it.
  opaque function With0326(a: uint32): uint32
  {
    if a < 0x73 then if a < 0x54 then if a < 0x53 then 0 else 0x218 else if a < 0x55 then 0x21A else 0 else if a < 0x75 then if a < 0x74 then 0x219 else
    0x21B else 0
  }

  // What becomes one character with 0327 behind it.
  opaque function With0327(a: uint32): uint32
  {
    if a < 0x63 then if a < 0x4C then if a < 0x47 then if a < 0x45 then if a < 0x44 then if a < 0x43 then 0 else 0xC7 else 0x1E10 else if a < 0x46 then 0x228
    else 0 else if a < 0x49 then if a < 0x48 then 0x122 else 0x1E28 else if a < 0x4B then 0 else 0x136 else if a < 0x52 then if a < 0x4E then if a < 0x4D
    then 0x13B else 0 else if a < 0x4F then 0x145 else 0 else if a < 0x54 then if a < 0x53 then 0x156 else 0x15E else if a < 0x55 then 0x162 else 0 else if
    a < 0x6C then if a < 0x67 then if a < 0x65 then if a < 0x64 then 0xE7 else 0x1E11 else if a < 0x66 then 0x229 else 0 else if a < 0x69 then if a < 0x68
    then 0x123 else 0x1E29 else if a < 0x6B then 0 else 0x137 else if a < 0x72 then if a < 0x6E then if a < 0x6D then 0x13C else 0 else if a < 0x6F then
    0x146 else 0 else if a < 0x74 then if a < 0x73 then 0x157 else 0x15F else if a < 0x75 then 0x163 else 0
  }

  // What becomes one character with 0328 behind it.
  opaque function With0328(a: uint32): uint32
  {
    if a < 0x61 then if a < 0x4A then if a < 0x45 then if a == 0x41 then 0x104 else 0 else if a < 0x49 then if a < 0x46 then 0x118 else 0 else 0x12E else if
    a < 0x55 then if a == 0x4F then 0x1EA else 0 else if a < 0x56 then 0x172 else 0 else if a < 0x6A then if a < 0x66 then if a < 0x65 then if a < 0x62 then
    0x105 else 0 else 0x119 else if a < 0x69 then 0 else 0x12F else if a < 0x75 then if a == 0x6F then 0x1EB else 0 else if a < 0x76 then 0x173 else 0
  }

  // What becomes one character with 032D behind it.
  opaque function With032D(a: uint32): uint32
  {
    if a < 0x64 then if a < 0x4E then if a < 0x46 then if a < 0x45 then if a < 0x44 then 0 else 0x1E12 else 0x1E18 else if a == 0x4C then 0x1E3C else 0 else
    if a < 0x55 then if a < 0x54 then if a < 0x4F then 0x1E4A else 0 else 0x1E70 else if a < 0x56 then 0x1E76 else 0 else if a < 0x6E then if a < 0x6C then
    if a < 0x66 then if a < 0x65 then 0x1E13 else 0x1E19 else 0 else if a < 0x6D then 0x1E3D else 0 else if a < 0x75 then if a < 0x74 then if a < 0x6F then
    0x1E4B else 0 else 0x1E71 else if a < 0x76 then 0x1E77 else 0
  }

  // What becomes one character with 032E behind it.
  opaque function With032E(a: uint32): uint32
  {
    if a < 0x68 then if a == 0x48 then 0x1E2A else 0 else if a < 0x69 then 0x1E2B else 0
  }

  // What becomes one character with 0330 behind it.
  opaque function With0330(a: uint32): uint32
  {
    if a < 0x65 then if a < 0x4A then if a < 0x46 then if a < 0x45 then 0 else 0x1E1A else if a < 0x49 then 0 else 0x1E2C else if a == 0x55 then 0x1E74 else
    0 else if a < 0x6A then if a < 0x69 then if a < 0x66 then 0x1E1B else 0 else 0x1E2D else if a == 0x75 then 0x1E75 else 0
  }

  // What becomes one character with 0331 behind it.
  opaque function With0331(a: uint32): uint32
  {
    if a < 0x63 then if a < 0x4F then if a < 0x4B then if a < 0x44 then if a == 0x42 then 0x1E06 else 0 else if a < 0x45 then 0x1E0E else 0 else if a < 0x4D
    then if a < 0x4C then 0x1E34 else 0x1E3A else if a < 0x4E then 0 else 0x1E48 else if a < 0x55 then if a < 0x53 then if a < 0x52 then 0 else 0x1E5E else
    if a < 0x54 then 0 else 0x1E6E else if a < 0x5B then if a < 0x5A then 0 else 0x1E94 else if a < 0x62 then 0 else 0x1E07 else if a < 0x6E then if a < 0x69
    then if a < 0x65 then if a < 0x64 then 0 else 0x1E0F else if a < 0x68 then 0 else 0x1E96 else if a < 0x6C then if a < 0x6B then 0 else 0x1E35 else if
    a < 0x6D then 0x1E3B else 0 else if a < 0x74 then if a < 0x72 then if a < 0x6F then 0x1E49 else 0 else if a < 0x73 then 0x1E5F else 0 else if a < 0x7A
    then if a < 0x75 then 0x1E6F else 0 else if a < 0x7B then 0x1E95 else 0
  }

  opaque function With0338From0000(a: uint32): uint32
  {
    if a < 0x2208 then if a < 0x2195 then if a < 0x2190 then if a < 0x3E then if a < 0x3D then if a < 0x3C then 0 else 0x226E else 0x2260 else if a < 0x3F
    then 0x226F else 0 else if a < 0x2193 then if a < 0x2192 then if a < 0x2191 then 0x219A else 0 else 0x219B else if a < 0x2194 then 0 else 0x21AE else if
    a < 0x21D4 then if a < 0x21D2 then if a == 0x21D0 then 0x21CD else 0 else if a < 0x21D3 then 0x21CF else 0 else if a < 0x2203 then if a < 0x21D5 then
    0x21CE else 0 else if a < 0x2204 then 0x2204 else 0 else if a < 0x223D then if a < 0x2224 then if a < 0x220C then if a < 0x220B then if a < 0x2209 then
    0x2209 else 0 else 0x220C else if a < 0x2223 then 0 else 0x2224 else if a < 0x2226 then if a < 0x2225 then 0 else 0x2226 else if a < 0x223C then 0 else
    0x2241 else if a < 0x2248 then if a < 0x2245 then if a == 0x2243 then 0x2244 else 0 else if a < 0x2246 then 0x2247 else 0 else if a < 0x224D then if
    a < 0x2249 then 0x2249 else 0 else if a < 0x224E then 0x226D else 0
  }

  opaque function With0338From2261(a: uint32): uint32
  {
    if a < 0x2286 then if a < 0x2278 then if a < 0x2272 then if a < 0x2265 then if a < 0x2264 then if a < 0x2262 then 0x2262 else 0 else 0x2270 else if
    a < 0x2266 then 0x2271 else 0 else if a < 0x2276 then if a < 0x2274 then if a < 0x2273 then 0x2274 else 0x2275 else 0 else if a < 0x2277 then 0x2278 else
    0x2279 else if a < 0x227E then if a < 0x227C then if a < 0x227B then if a < 0x227A then 0 else 0x2280 else 0x2281 else if a < 0x227D then 0x22E0 else
    0x22E1 else if a < 0x2283 then if a < 0x2282 then 0 else 0x2284 else if a < 0x2284 then 0x2285 else 0 else if a < 0x22A9 then if a < 0x2293 then if
    a < 0x2291 then if a < 0x2288 then if a < 0x2287 then 0x2288 else 0x2289 else 0 else if a < 0x2292 then 0x22E2 else 0x22E3 else if a < 0x22A3 then if
    a < 0x22A2 then 0 else 0x22AC else if a < 0x22A8 then 0 else 0x22AD else if a < 0x22B3 then if a < 0x22AC then if a < 0x22AB then if a < 0x22AA then
    0x22AE else 0 else 0x22AF else if a < 0x22B2 then 0 else 0x22EA else if a < 0x22B5 then if a < 0x22B4 then 0x22EB else 0x22EC else if a < 0x22B6 then
    0x22ED else 0
  }

  // What becomes one character with 0338 behind it.
  opaque function With0338(a: uint32): uint32
  {
    if a < 0x2261 then With0338From0000(a) else With0338From2261(a)
  }

  // What becomes one character with 0342 behind it.
  opaque function With0342(a: uint32): uint32
  {
    if a < 0x1F28 then if a < 0x3CA then if a < 0x3B8 then if a < 0x3B1 then if a == 0xA8 then 0x1FC1 else 0 else if a < 0x3B7 then if a < 0x3B2 then 0x1FB6
    else 0 else 0x1FC6 else if a < 0x3C5 then if a == 0x3B9 then 0x1FD6 else 0 else if a < 0x3C9 then if a < 0x3C6 then 0x1FE6 else 0 else 0x1FF6 else if
    a < 0x1F08 then if a < 0x1F00 then if a < 0x3CC then if a < 0x3CB then 0x1FD7 else 0x1FE7 else 0 else if a < 0x1F02 then if a < 0x1F01 then 0x1F06 else
    0x1F07 else 0 else if a < 0x1F20 then if a < 0x1F0A then if a < 0x1F09 then 0x1F0E else 0x1F0F else 0 else if a < 0x1F22 then if a < 0x1F21 then 0x1F26
    else 0x1F27 else 0 else if a < 0x1F59 then if a < 0x1F38 then if a < 0x1F30 then if a < 0x1F2A then if a < 0x1F29 then 0x1F2E else 0x1F2F else 0 else if
    a < 0x1F32 then if a < 0x1F31 then 0x1F36 else 0x1F37 else 0 else if a < 0x1F50 then if a < 0x1F3A then if a < 0x1F39 then 0x1F3E else 0x1F3F else 0 else
    if a < 0x1F52 then if a < 0x1F51 then 0x1F56 else 0x1F57 else 0 else if a < 0x1F69 then if a < 0x1F61 then if a < 0x1F60 then if a < 0x1F5A then 0x1F5F
    else 0 else 0x1F66 else if a < 0x1F68 then if a < 0x1F62 then 0x1F67 else 0 else 0x1F6E else if a < 0x1FC0 then if a < 0x1FBF then if a < 0x1F6A then
    0x1F6F else 0 else 0x1FCF else if a == 0x1FFE then 0x1FDF else 0
  }

  opaque function With0345From0000(a: uint32): uint32
  {
    if a < 0x1F01 then if a < 0x3AF then if a < 0x3A9 then if a < 0x397 then if a == 0x391 then 0x1FBC else 0 else if a < 0x398 then 0x1FCC else 0 else if
    a < 0x3AD then if a < 0x3AC then if a < 0x3AA then 0x1FFC else 0 else 0x1FB4 else if a < 0x3AE then 0 else 0x1FC4 else if a < 0x3C9 then if a < 0x3B7
    then if a == 0x3B1 then 0x1FB3 else 0 else if a < 0x3B8 then 0x1FC3 else 0 else if a < 0x3CF then if a < 0x3CE then if a < 0x3CA then 0x1FF3 else 0 else
    0x1FF4 else if a < 0x1F00 then 0 else 0x1F80 else if a < 0x1F0B then if a < 0x1F06 then if a < 0x1F04 then if a < 0x1F03 then if a < 0x1F02 then 0x1F81
    else 0x1F82 else 0x1F83 else if a < 0x1F05 then 0x1F84 else 0x1F85 else if a < 0x1F09 then if a < 0x1F08 then if a < 0x1F07 then 0x1F86 else 0x1F87 else
    0x1F88 else if a < 0x1F0A then 0x1F89 else 0x1F8A else if a < 0x1F10 then if a < 0x1F0E then if a < 0x1F0D then if a < 0x1F0C then 0x1F8B else 0x1F8C
    else 0x1F8D else if a < 0x1F0F then 0x1F8E else 0x1F8F else if a < 0x1F22 then if a < 0x1F21 then if a < 0x1F20 then 0 else 0x1F90 else 0x1F91 else if
    a < 0x1F23 then 0x1F92 else 0x1F93
  }

  opaque function With0345From1F24(a: uint32): uint32
  {
    if a < 0x1F68 then if a < 0x1F2F then if a < 0x1F2A then if a < 0x1F27 then if a < 0x1F26 then if a < 0x1F25 then 0x1F94 else 0x1F95 else 0x1F96 else if
    a < 0x1F29 then if a < 0x1F28 then 0x1F97 else 0x1F98 else 0x1F99 else if a < 0x1F2D then if a < 0x1F2C then if a < 0x1F2B then 0x1F9A else 0x1F9B else
    0x1F9C else if a < 0x1F2E then 0x1F9D else 0x1F9E else if a < 0x1F63 then if a < 0x1F61 then if a < 0x1F60 then if a < 0x1F30 then 0x1F9F else 0 else
    0x1FA0 else if a < 0x1F62 then 0x1FA1 else 0x1FA2 else if a < 0x1F66 then if a < 0x1F65 then if a < 0x1F64 then 0x1FA3 else 0x1FA4 else 0x1FA5 else if
    a < 0x1F67 then 0x1FA6 else 0x1FA7 else if a < 0x1F74 then if a < 0x1F6D then if a < 0x1F6B then if a < 0x1F6A then if a < 0x1F69 then 0x1FA8 else 0x1FA9
    else 0x1FAA else if a < 0x1F6C then 0x1FAB else 0x1FAC else if a < 0x1F70 then if a < 0x1F6F then if a < 0x1F6E then 0x1FAD else 0x1FAE else 0x1FAF else
    if a < 0x1F71 then 0x1FB2 else 0 else if a < 0x1FB7 then if a < 0x1F7D then if a < 0x1F7C then if a < 0x1F75 then 0x1FC2 else 0 else 0x1FF2 else if
    a < 0x1FB6 then 0 else 0x1FB7 else if a < 0x1FF6 then if a == 0x1FC6 then 0x1FC7 else 0 else if a < 0x1FF7 then 0x1FF7 else 0
  }

  // What becomes one character with 0345 behind it.
  opaque function With0345(a: uint32): uint32
  {
    if a < 0x1F24 then With0345From0000(a) else With0345From1F24(a)
  }

  // What becomes one character with 0653 behind it.
  opaque function With0653(a: uint32): uint32
  {
    if a == 0x627 then 0x622 else 0
  }

  // What becomes one character with 0654 behind it.
  opaque function With0654(a: uint32): uint32
  {
    if a < 0x6C1 then if a < 0x649 then if a < 0x628 then if a < 0x627 then 0 else 0x623 else if a < 0x648 then 0 else 0x624 else if a == 0x64A then 0x626
    else 0 else if a < 0x6D3 then if a < 0x6D2 then if a < 0x6C2 then 0x6C2 else 0 else 0x6D3 else if a == 0x6D5 then 0x6C0 else 0
  }

  // What becomes one character with 0655 behind it.
  opaque function With0655(a: uint32): uint32
  {
    if a == 0x627 then 0x625 else 0
  }

  // What becomes one character with 093C behind it.
  opaque function With093C(a: uint32): uint32
  {
    if a < 0x931 then if a < 0x929 then if a < 0x928 then 0 else 0x929 else if a < 0x930 then 0 else 0x931 else if a == 0x933 then 0x934 else 0
  }

  // What becomes one character with 09BE behind it.
  opaque function With09BE(a: uint32): uint32
  {
    if a == 0x9C7 then 0x9CB else 0
  }

  // What becomes one character with 09D7 behind it.
  opaque function With09D7(a: uint32): uint32
  {
    if a == 0x9C7 then 0x9CC else 0
  }

  // What becomes one character with 0B3E behind it.
  opaque function With0B3E(a: uint32): uint32
  {
    if a == 0xB47 then 0xB4B else 0
  }

  // What becomes one character with 0B56 behind it.
  opaque function With0B56(a: uint32): uint32
  {
    if a == 0xB47 then 0xB48 else 0
  }

  // What becomes one character with 0B57 behind it.
  opaque function With0B57(a: uint32): uint32
  {
    if a == 0xB47 then 0xB4C else 0
  }

  // What becomes one character with 0BBE behind it.
  opaque function With0BBE(a: uint32): uint32
  {
    if a < 0xBC7 then if a < 0xBC6 then 0 else 0xBCA else if a < 0xBC8 then 0xBCB else 0
  }

  // What becomes one character with 0BD7 behind it.
  opaque function With0BD7(a: uint32): uint32
  {
    if a < 0xBC6 then if a == 0xB92 then 0xB94 else 0 else if a < 0xBC7 then 0xBCC else 0
  }

  // What becomes one character with 0C56 behind it.
  opaque function With0C56(a: uint32): uint32
  {
    if a == 0xC46 then 0xC48 else 0
  }

  // What becomes one character with 0CC2 behind it.
  opaque function With0CC2(a: uint32): uint32
  {
    if a == 0xCC6 then 0xCCA else 0
  }

  // What becomes one character with 0CD5 behind it.
  opaque function With0CD5(a: uint32): uint32
  {
    if a < 0xCC7 then if a < 0xCC0 then if a < 0xCBF then 0 else 0xCC0 else if a < 0xCC6 then 0 else 0xCC7 else if a == 0xCCA then 0xCCB else 0
  }

  // What becomes one character with 0CD6 behind it.
  opaque function With0CD6(a: uint32): uint32
  {
    if a == 0xCC6 then 0xCC8 else 0
  }

  // What becomes one character with 0D3E behind it.
  opaque function With0D3E(a: uint32): uint32
  {
    if a < 0xD47 then if a < 0xD46 then 0 else 0xD4A else if a < 0xD48 then 0xD4B else 0
  }

  // What becomes one character with 0D57 behind it.
  opaque function With0D57(a: uint32): uint32
  {
    if a == 0xD46 then 0xD4C else 0
  }

  // What becomes one character with 0DCA behind it.
  opaque function With0DCA(a: uint32): uint32
  {
    if a < 0xDDC then if a == 0xDD9 then 0xDDA else 0 else if a < 0xDDD then 0xDDD else 0
  }

  // What becomes one character with 0DCF behind it.
  opaque function With0DCF(a: uint32): uint32
  {
    if a == 0xDD9 then 0xDDC else 0
  }

  // What becomes one character with 0DDF behind it.
  opaque function With0DDF(a: uint32): uint32
  {
    if a == 0xDD9 then 0xDDE else 0
  }

  // What becomes one character with 102E behind it.
  opaque function With102E(a: uint32): uint32
  {
    if a == 0x1025 then 0x1026 else 0
  }

  // What becomes one character with 1B35 behind it.
  opaque function With1B35(a: uint32): uint32
  {
    if a < 0x1B11 then if a < 0x1B0A then if a < 0x1B07 then if a == 0x1B05 then 0x1B06 else 0 else if a < 0x1B09 then if a < 0x1B08 then 0x1B08 else 0 else
    0x1B0A else if a < 0x1B0D then if a == 0x1B0B then 0x1B0C else 0 else if a < 0x1B0E then 0x1B0E else 0 else if a < 0x1B3E then if a < 0x1B3B then if
    a < 0x1B3A then if a < 0x1B12 then 0x1B12 else 0 else 0x1B3B else if a == 0x1B3C then 0x1B3D else 0 else if a < 0x1B42 then if a < 0x1B40 then if
    a < 0x1B3F then 0x1B40 else 0x1B41 else 0 else if a < 0x1B43 then 0x1B43 else 0
  }

  opaque function With3099From0000(a: uint32): uint32
  {
    if a < 0x3060 then if a < 0x3054 then if a < 0x304E then if a < 0x304B then if a == 0x3046 then 0x3094 else 0 else if a < 0x304D then if a < 0x304C then
    0x304C else 0 else 0x304E else if a < 0x3051 then if a == 0x304F then 0x3050 else 0 else if a < 0x3053 then if a < 0x3052 then 0x3052 else 0 else 0x3054
    else if a < 0x305A then if a < 0x3057 then if a == 0x3055 then 0x3056 else 0 else if a < 0x3059 then if a < 0x3058 then 0x3058 else 0 else 0x305A else if
    a < 0x305D then if a == 0x305B then 0x305C else 0 else if a < 0x305F then if a < 0x305E then 0x305E else 0 else 0x3060 else if a < 0x3073 then if
    a < 0x3067 then if a < 0x3064 then if a == 0x3061 then 0x3062 else 0 else if a < 0x3066 then if a < 0x3065 then 0x3065 else 0 else 0x3067 else if
    a < 0x306F then if a == 0x3068 then 0x3069 else 0 else if a < 0x3072 then if a < 0x3070 then 0x3070 else 0 else 0x3073 else if a < 0x307C then if
    a < 0x3078 then if a == 0x3075 then 0x3076 else 0 else if a < 0x307B then if a < 0x3079 then 0x3079 else 0 else 0x307C else if a < 0x30A6 then if
    a == 0x309D then 0x309E else 0 else if a < 0x30A7 then 0x30F4 else 0
  }

  opaque function With3099From30AB(a: uint32): uint32
  {
    if a < 0x30C4 then if a < 0x30B7 then if a < 0x30B1 then if a < 0x30AE then if a < 0x30AD then if a < 0x30AC then 0x30AC else 0 else 0x30AE else if
    a == 0x30AF then 0x30B0 else 0 else if a < 0x30B4 then if a < 0x30B3 then if a < 0x30B2 then 0x30B2 else 0 else 0x30B4 else if a == 0x30B5 then 0x30B6
    else 0 else if a < 0x30BD then if a < 0x30BA then if a < 0x30B9 then if a < 0x30B8 then 0x30B8 else 0 else 0x30BA else if a == 0x30BB then 0x30BC else 0
    else if a < 0x30C0 then if a < 0x30BF then if a < 0x30BE then 0x30BE else 0 else 0x30C0 else if a == 0x30C1 then 0x30C2 else 0 else if a < 0x30D8 then if
    a < 0x30CF then if a < 0x30C7 then if a < 0x30C6 then if a < 0x30C5 then 0x30C5 else 0 else 0x30C7 else if a == 0x30C8 then 0x30C9 else 0 else if
    a < 0x30D3 then if a < 0x30D2 then if a < 0x30D0 then 0x30D0 else 0 else 0x30D3 else if a == 0x30D5 then 0x30D6 else 0 else if a < 0x30F1 then if
    a < 0x30DC then if a < 0x30DB then if a < 0x30D9 then 0x30D9 else 0 else 0x30DC else if a < 0x30F0 then if a < 0x30EF then 0 else 0x30F7 else 0x30F8 else
    if a < 0x30FD then if a < 0x30F3 then if a < 0x30F2 then 0x30F9 else 0x30FA else 0 else if a < 0x30FE then 0x30FE else 0
  }

  // What becomes one character with 3099 behind it.
  opaque function With3099(a: uint32): uint32
  {
    if a < 0x30AB then With3099From0000(a) else With3099From30AB(a)
  }

  // What becomes one character with 309A behind it.
  opaque function With309A(a: uint32): uint32
  {
    if a < 0x30CF then if a < 0x3076 then if a < 0x3072 then if a == 0x306F then 0x3071 else 0 else if a < 0x3075 then if a < 0x3073 then 0x3074 else 0 else
    0x3077 else if a < 0x307B then if a == 0x3078 then 0x307A else 0 else if a < 0x307C then 0x307D else 0 else if a < 0x30D6 then if a < 0x30D3 then if
    a < 0x30D2 then if a < 0x30D0 then 0x30D1 else 0 else 0x30D4 else if a < 0x30D5 then 0 else 0x30D7 else if a < 0x30DB then if a == 0x30D8 then 0x30DA
    else 0 else if a < 0x30DC then 0x30DD else 0
  }

  // What becomes one character with 110BA behind it.
  opaque function With110BA(a: uint32): uint32
  {
    if a < 0x1109C then if a < 0x1109A then if a < 0x11099 then 0 else 0x1109A else if a < 0x1109B then 0 else 0x1109C else if a == 0x110A5 then 0x110AB else
    0
  }

  // What becomes one character with 11127 behind it.
  opaque function With11127(a: uint32): uint32
  {
    if a < 0x11132 then if a < 0x11131 then 0 else 0x1112E else if a < 0x11133 then 0x1112F else 0
  }

  // What becomes one character with 1133E behind it.
  opaque function With1133E(a: uint32): uint32
  {
    if a == 0x11347 then 0x1134B else 0
  }

  // What becomes one character with 11357 behind it.
  opaque function With11357(a: uint32): uint32
  {
    if a == 0x11347 then 0x1134C else 0
  }

  // What becomes one character with 113B8 behind it.
  opaque function With113B8(a: uint32): uint32
  {
    if a == 0x113C2 then 0x113C7 else 0
  }

  // What becomes one character with 113BB behind it.
  opaque function With113BB(a: uint32): uint32
  {
    if a == 0x11384 then 0x11385 else 0
  }

  // What becomes one character with 113C2 behind it.
  opaque function With113C2(a: uint32): uint32
  {
    if a < 0x113C2 then if a == 0x1138B then 0x1138E else 0 else if a < 0x113C3 then 0x113C5 else 0
  }

  // What becomes one character with 113C9 behind it.
  opaque function With113C9(a: uint32): uint32
  {
    if a < 0x11391 then if a < 0x11383 then if a < 0x11382 then 0 else 0x11383 else if a < 0x11390 then 0 else 0x11391 else if a == 0x113C2 then 0x113C8 else
    0
  }

  // What becomes one character with 114B0 behind it.
  opaque function With114B0(a: uint32): uint32
  {
    if a == 0x114B9 then 0x114BC else 0
  }

  // What becomes one character with 114BA behind it.
  opaque function With114BA(a: uint32): uint32
  {
    if a == 0x114B9 then 0x114BB else 0
  }

  // What becomes one character with 114BD behind it.
  opaque function With114BD(a: uint32): uint32
  {
    if a == 0x114B9 then 0x114BE else 0
  }

  // What becomes one character with 115AF behind it.
  opaque function With115AF(a: uint32): uint32
  {
    if a < 0x115B9 then if a < 0x115B8 then 0 else 0x115BA else if a < 0x115BA then 0x115BB else 0
  }

  // What becomes one character with 11930 behind it.
  opaque function With11930(a: uint32): uint32
  {
    if a == 0x11935 then 0x11938 else 0
  }

  // What becomes one character with 1611E behind it.
  opaque function With1611E(a: uint32): uint32
  {
    if a == 0x1611E then 0x16121 else 0
  }

  // What becomes one character with 1611F behind it.
  opaque function With1611F(a: uint32): uint32
  {
    if a < 0x16122 then if a < 0x1611F then if a < 0x1611E then 0 else 0x16123 else if a < 0x16121 then 0 else 0x16126 else if a < 0x16129 then if
    a < 0x16123 then 0x16127 else 0 else if a < 0x1612A then 0x16124 else 0
  }

  // What becomes one character with 16120 behind it.
  opaque function With16120(a: uint32): uint32
  {
    if a < 0x16121 then if a == 0x1611E then 0x16125 else 0 else if a < 0x16122 then 0x16128 else 0
  }

  // What becomes one character with 16129 behind it.
  opaque function With16129(a: uint32): uint32
  {
    if a == 0x1611E then 0x16122 else 0
  }

  // What becomes one character with 16D67 behind it.
  opaque function With16D67(a: uint32): uint32
  {
    if a < 0x16D68 then if a < 0x16D64 then if a < 0x16D63 then 0 else 0x16D69 else if a < 0x16D67 then 0 else 0x16D68 else if a == 0x16D69 then 0x16D6A else
    0
  }

  opaque function CompositeOfFrom0000(a: uint32, b: uint32): uint32
  {
    if b < 0x30F then if b < 0x307 then if b < 0x303 then if b < 0x301 then if b < 0x300 then 0 else With0300(a) else if b < 0x302 then With0301(a) else
    With0302(a) else if b < 0x305 then if b < 0x304 then With0303(a) else With0304(a) else if b < 0x306 then 0 else With0306(a) else if b < 0x30B then if
    b < 0x309 then if b < 0x308 then With0307(a) else With0308(a) else if b < 0x30A then With0309(a) else With030A(a) else if b < 0x30D then if b < 0x30C
    then With030B(a) else With030C(a) else 0 else if b < 0x31C then if b < 0x313 then if b < 0x311 then if b < 0x310 then With030F(a) else 0 else if
    b < 0x312 then With0311(a) else 0 else if b < 0x315 then if b < 0x314 then With0313(a) else With0314(a) else if b < 0x31B then 0 else With031B(a) else if
    b < 0x326 then if b < 0x324 then if b < 0x323 then 0 else With0323(a) else if b < 0x325 then With0324(a) else With0325(a) else if b < 0x328 then if
    b < 0x327 then With0326(a) else With0327(a) else With0328(a)
  }

  opaque function CompositeOfFrom0329(a: uint32, b: uint32): uint32
  {
    if b < 0x655 then if b < 0x339 then if b < 0x330 then if b < 0x32E then if b < 0x32D then 0 else With032D(a) else if b < 0x32F then With032E(a) else 0
    else if b < 0x332 then if b < 0x331 then With0330(a) else With0331(a) else if b < 0x338 then 0 else With0338(a) else if b < 0x346 then if b < 0x343 then
    if b < 0x342 then 0 else With0342(a) else if b < 0x345 then 0 else With0345(a) else if b < 0x654 then if b < 0x653 then 0 else With0653(a) else
    With0654(a) else if b < 0xB3E then if b < 0x9BE then if b < 0x93C then if b < 0x656 then With0655(a) else 0 else if b < 0x93D then With093C(a) else 0
    else if b < 0x9D7 then if b < 0x9BF then With09BE(a) else 0 else if b < 0x9D8 then With09D7(a) else 0 else if b < 0xB58 then if b < 0xB56 then if
    b < 0xB3F then With0B3E(a) else 0 else if b < 0xB57 then With0B56(a) else With0B57(a) else if b == 0xBBE then With0BBE(a) else 0
  }

  opaque function CompositeOfFrom0BD7(a: uint32, b: uint32): uint32
  {
    if b < 0xDCF then if b < 0xCD7 then if b < 0xCC2 then if b < 0xC56 then if b < 0xBD8 then With0BD7(a) else 0 else if b < 0xC57 then With0C56(a) else 0
    else if b < 0xCD5 then if b < 0xCC3 then With0CC2(a) else 0 else if b < 0xCD6 then With0CD5(a) else With0CD6(a) else if b < 0xD58 then if b < 0xD3F then
    if b < 0xD3E then 0 else With0D3E(a) else if b < 0xD57 then 0 else With0D57(a) else if b == 0xDCA then With0DCA(a) else 0 else if b < 0x3099 then if
    b < 0x102E then if b < 0xDDF then if b < 0xDD0 then With0DCF(a) else 0 else if b < 0xDE0 then With0DDF(a) else 0 else if b < 0x1B35 then if b < 0x102F
    then With102E(a) else 0 else if b < 0x1B36 then With1B35(a) else 0 else if b < 0x110BB then if b < 0x309B then if b < 0x309A then With3099(a) else
    With309A(a) else if b < 0x110BA then 0 else With110BA(a) else if b == 0x11127 then With11127(a) else 0
  }

  opaque function CompositeOfFrom1133E(a: uint32, b: uint32): uint32
  {
    if b < 0x114BB then if b < 0x113C2 then if b < 0x113B8 then if b < 0x11357 then if b < 0x1133F then With1133E(a) else 0 else if b < 0x11358 then
    With11357(a) else 0 else if b < 0x113BB then if b < 0x113B9 then With113B8(a) else 0 else if b < 0x113BC then With113BB(a) else 0 else if b < 0x114B0
    then if b < 0x113C9 then if b < 0x113C3 then With113C2(a) else 0 else if b < 0x113CA then With113C9(a) else 0 else if b < 0x114BA then if b < 0x114B1
    then With114B0(a) else 0 else With114BA(a) else if b < 0x1611F then if b < 0x115B0 then if b < 0x114BE then if b < 0x114BD then 0 else With114BD(a) else
    if b < 0x115AF then 0 else With115AF(a) else if b < 0x11931 then if b < 0x11930 then 0 else With11930(a) else if b < 0x1611E then 0 else With1611E(a)
    else if b < 0x1612A then if b < 0x16121 then if b < 0x16120 then With1611F(a) else With16120(a) else if b < 0x16129 then 0 else With16129(a) else if
    b == 0x16D67 then With16D67(a) else 0
  }

  // The character that the two become in NFC. 0: none. Without Hangul.
  opaque function CompositeOf(a: uint32, b: uint32): uint32
  {
    if b < 0xBD7 then if b < 0x329 then CompositeOfFrom0000(a, b) else CompositeOfFrom0329(a, b) else if b < 0x1133E then CompositeOfFrom0BD7(a, b) else
    CompositeOfFrom1133E(a, b)
  }
}
