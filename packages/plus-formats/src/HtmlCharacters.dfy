// The names of characters in HTML: &eacute; and 2,124 others, from the table of the standard. As numbers, so that one is found without a look at all the others' letters.
module Plus.HtmlCharacters {
  import opened Std.Wrappers
  import opened Std.BoundedInts

  // The characters of "eacute". For most it is one, for some two.
  function Named(name: string): Option<string>
    requires forall c <- name :: IsNamed(c)
  {
    if name == "" then None
    else
      var characters := if |name| > 10 then Long(name[0], Code(name[..10]), name[10..]) else Short(name[0], Code(name));
      if characters == "" then None else Some(characters)
  }

  predicate IsNamed(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' }

  function Digit(c: char): (r: uint64)
    requires IsNamed(c)
    ensures 1 <= r <= 62
  { if 'a' <= c then c as uint64 - 96 else if 'A' <= c then c as uint64 - 38 else c as uint64 + 5 }

  const Limits: seq<nat> := [1, 63, 3969, 250047, 15752961, 992436543, 62523502209, 3938980639167, 248155780267521, 15633814156853823, 984930291881790849]

  // A number of its own for each name of up to ten letters: its digits with base 63.
  function Code(name: string): (r: uint64)
    requires |name| <= 10 && forall c <- name :: IsNamed(c)
    ensures r as int < Limits[|name|]
  { if name == "" then 0 else var before := Code(name[..|name| - 1]); before * 63 + Digit(name[|name| - 1]) }
  by method {
    r := 0;
    for i := 0 to |name|
      invariant r as int < Limits[i] && r == Code(name[..i])
    { assert name[..i + 1][..i] == name[..i]; r := r * 63 + Digit(name[i]); }
    assert name[..|name|] == name;
  }

  // Those that are read without a semicolon too, as in &copy 2026.
  predicate IsOld(name: string)
    requires |name| <= 6 && forall c <- name :: IsNamed(c)
  {
    match Code(name)
    case 433129606 => true case 109662 => true case 26812374377 => true case 426116946 => true case 26910563594 => true case 429867403 => true case 27113144189 => true
    case 6835449 => true case 7416789 => true case 28829185320 => true case 125971 => true case 30782120549 => true case 489128790 => true case 30880309766 => true
    case 7835637 => true case 2125 => true case 34751866721 => true case 552140634 => true case 34850055938 => true case 8835825 => true case 2440 => true
    case 40014819248 => true case 40706485979 => true case 646658400 => true case 40804675196 => true case 40992210260 => true case 41007255791 => true
    case 10336107 => true case 10941193 => true case 176622 => true case 733303345 => true case 46661105237 => true case 741176166 => true case 46759294454 => true
    case 11836389 => true case 50630851409 => true case 1009024259 => true case 16539960 => true case 16587716 => true case 17051398 => true case 1107213476 => true
    case 4804 => true case 20290417 => true case 1309794071 => true case 334227 => true case 2273935437 => true case 3025835202 => true case 48525573 => true
    case 770888 => true case 810709 => true case 3312694427 => true case 16198 => true case 4117059833 => true case 4978770431 => true case 79551804 => true
    case 5076959648 => true case 21113 => true case 1334415 => true case 6238437967 => true case 6238437969 => true case 6238438095 => true case 461 => true
    case 8948516603 => true case 142563648 => true case 143122341 => true case 9046705820 => true case 9205001273 => true case 2334603 => true case 189354390 => true
    case 776 => true case 3254787 => true case 207051972 => true case 13044468737 => true case 3509809 => true case 56531 => true case 14211469130 => true
    case 14903135861 => true case 237081414 => true case 15001325078 => true case 3822405 => true case 3822412 => true case 15188860142 => true case 15203905673 => true
    case 3834885 => true case 4005856 => true case 16073347451 => true case 255882316 => true case 4335113 => true case 283872156 => true case 71764 => true
    case 4770947 => true case 75940 => true case 4835304 => true case 4835305 => true case 4835306 => true case 305855683 => true case 317120279 => true
    case 317361574 => true case 20857755119 => true case 331599180 => true case 20955944336 => true case 84180 => true case 5335167 => true case 24827501291 => true
    case 99554 => true case 6335355 => true
    case _ => false
  }

  function Short(first: char, code: uint64): string {
    match first
    case 'A' => ShortLargeA(code)
    case 'B' => ShortLargeB(code)
    case 'C' => ShortLargeC(code)
    case 'D' => ShortLargeD(code)
    case 'E' => ShortLargeE(code)
    case 'F' => ShortLargeF(code)
    case 'G' => ShortLargeG(code)
    case 'H' => ShortLargeH(code)
    case 'I' => ShortLargeI(code)
    case 'J' => ShortLargeJ(code)
    case 'K' => ShortLargeK(code)
    case 'L' => ShortLargeL(code)
    case 'M' => ShortLargeM(code)
    case 'N' => ShortLargeN(code)
    case 'O' => ShortLargeO(code)
    case 'P' => ShortLargeP(code)
    case 'Q' => ShortLargeQ(code)
    case 'R' => ShortLargeR(code)
    case 'S' => ShortLargeS(code)
    case 'T' => ShortLargeT(code)
    case 'U' => ShortLargeU(code)
    case 'V' => ShortLargeV(code)
    case 'W' => ShortLargeW(code)
    case 'X' => ShortLargeX(code)
    case 'Y' => ShortLargeY(code)
    case 'Z' => ShortLargeZ(code)
    case 'a' => ShortSmallA(code)
    case 'b' => ShortSmallB(code)
    case 'c' => ShortSmallC(code)
    case 'd' => ShortSmallD(code)
    case 'e' => ShortSmallE(code)
    case 'f' => ShortSmallF(code)
    case 'g' => ShortSmallG(code)
    case 'h' => ShortSmallH(code)
    case 'i' => ShortSmallI(code)
    case 'j' => ShortSmallJ(code)
    case 'k' => ShortSmallK(code)
    case 'l' => ShortSmallL(code)
    case 'm' => ShortSmallM(code)
    case 'n' => ShortSmallN(code)
    case 'o' => ShortSmallO(code)
    case 'p' => ShortSmallP(code)
    case 'q' => ShortSmallQ(code)
    case 'r' => ShortSmallR(code)
    case 's' => ShortSmallS(code)
    case 't' => ShortSmallT(code)
    case 'u' => ShortSmallU(code)
    case 'v' => ShortSmallV(code)
    case 'w' => ShortSmallW(code)
    case 'x' => ShortSmallX(code)
    case 'y' => ShortSmallY(code)
    case 'z' => ShortSmallZ(code)
    case _ => ""
  }

  function ShortLargeA(code: uint64): string {
    match code
    case 433129606 => "Æ" case 109662 => "&" case 26812374377 => "Á" case 26831814665 => "Ă" case 426116946 => "Â" case 107377 => "А" case 107559 => "𝔄"
    case 26910563594 => "À" case 428394520 => "Α" case 428584734 => "Ā" case 108049 => "⩓" case 429109394 => "Ą" case 6811818 => "𝔸" case 429867403 => "Å"
    case 6826887 => "𝒜" case 27099879989 => "≔" case 27113144189 => "Ã" case 6835449 => "Ä"
    case _ => ""
  }

  function ShortLargeB(code: uint64): string {
    match code
    case 6952499617750352 => "∖" case 7006441 => "⫧" case 27808568617 => "⌆" case 111346 => "Б" case 1755667838048 => "∵" case 439059367494189685 => "ℬ"
    case 7022422 => "Β" case 111528 => "𝔅" case 7061865 => "𝔹" case 445604990 => "˘" case 7076934 => "ℬ" case 28122349832 => "≎"
    case _ => ""
  }

  function ShortLargeC(code: uint64): string {
    match code
    case 7386523 => "Ч" case 7416789 => "©" case 28797247463 => "Ć" case 115180 => "⋒" case 1814570846632 => "ℭ" case 28828241078 => "Č" case 28829185320 => "Ç"
    case 457622868 => "Ĉ" case 1816398705386 => "∰" case 7268204 => "Ċ" case 1818209057428 => "¸" case 7217107792101416 => "·" case 115497 => "ℭ" case 115614 => "Χ"
    case 7233097044265805 => "⊙" case 455685113791734454 => "⊕" case 460635161 => "∷" case 29020015148 => "⩴" case 7256484902257373 => "≡" case 29020491443 => "∯"
    case 7311912 => "ℂ" case 7256620814616893 => "∐" case 461397466 => "⨯" case 7326981 => "𝒞" case 116440 => "⋓" case 29115587860 => "≍"
    case _ => ""
  }

  function ShortLargeD(code: uint64): string {
    match code
    case 1920 => "ⅅ" case 120060330353968 => "⤑" case 7644508 => "Ђ" case 7680229 => "Ѕ" case 7708012 => "Џ" case 29790627696 => "\U{2021}" case 7506531 => "↡"
    case 472914814 => "⫤" case 29820677621 => "Ď" case 119284 => "Д" case 119397 => "∇" case 473887954 => "Δ" case 119466 => "𝔇" case 1884656059150 => "⋄"
    case 7561959 => "𝔻" case 120035 => "¨" case 30014511680 => "\U{20DC}" case 119127613115019 => "≐" case 7505073286438412 => "¨" case 7505210482178747 => "↓"
    case 7505210497880534 => "\U{311}" case 1890957616070 => "⊤" case 7505210072601761 => "⇓" case 7577028 => "𝒟" case 30077475887 => "Đ"
    case _ => ""
  }

  function ShortLargeE(code: uint64): string {
    match code
    case 125592 => "Ŋ" case 125971 => "Ð" case 30782120549 => "É" case 30813114164 => "Ě" case 489128790 => "Ê" case 123253 => "Э" case 7768298 => "Ė" case 123435 => "𝔈"
    case 30880309766 => "È" case 1950219843158 => "∈" case 491596578 => "Ē" case 492121238 => "Ę" case 7812006 => "𝔼" case 1954409158436 => "Ε" case 492676014 => "⩵"
    case 488949680880114116 => "≂" case 7827075 => "ℰ" case 7827448 => "⩳" case 124300 => "Η" case 7835637 => "Ë" case 31145931010 => "∃"
    case _ => ""
  }

  function ShortLargeF(code: uint64): string {
    match code
    case 127222 => "Ф" case 127404 => "𝔉" case 8062053 => "𝔽" case 31998872568 => "∀" case 504088242755072478 => "ℱ" case 8077122 => "ℱ"
    case _ => ""
  }

  function ShortLargeG(code: uint64): string {
    match code
    case 8394649 => "Ѓ" case 2125 => ">" case 520150177 => "Γ" case 32769461155 => "Ϝ" case 32786433923 => "Ğ" case 32798931492 => "Ģ" case 520634712 => "Ĝ"
    case 131191 => "Г" case 8268392 => "Ġ" case 131373 => "𝔊" case 2086 => "⋙" case 8312100 => "𝔾" case 8327169 => "𝒢" case 2099 => "≫"
    case _ => ""
  }

  function ShortLargeH(code: uint64): string {
    match code
    case 34179293761 => "Ъ" case 535862954 => "ˇ" case 135029 => "^" case 536387673 => "Ĥ" case 135342 => "ℌ" case 8562147 => "ℍ" case 8577216 => "ℋ"
    case 34047222059 => "Ħ" case 8520844299707640 => "≏"
    case _ => ""
  }

  function ShortLargeI(code: uint64): string {
    match code
    case 8874898 => "Е" case 560403529 => "Ĳ" case 8914588 => "Ё" case 34751866721 => "Í" case 552140634 => "Î" case 139129 => "И" case 8768486 => "İ" case 139311 => "ℑ"
    case 34850055938 => "Ì" case 2218 => "ℑ" case 554608422 => "Ī" case 550413906431309648 => "ⅈ" case 2201479336369 => "⇒" case 139817 => "∬" case 138759580719282 => "∫"
    case 555133082 => "Į" case 8812194 => "𝕀" case 8812441 => "Ι" case 8827263 => "ℐ" case 35052636533 => "Ĩ" case 556648495 => "І" case 8835825 => "Ï"
    case _ => ""
  }

  function ShortLargeJ(code: uint64): string {
    match code
    case 567893595 => "Ĵ" case 143098 => "Й" case 143280 => "𝔍" case 9062241 => "𝕁" case 9077310 => "𝒥" case 36028343698 => "Ј" case 572401456 => "Є"
    case _ => ""
  }

  function ShortLargeK(code: uint64): string {
    match code
    case 9386899 => "Х" case 9394837 => "Ќ" case 583174117 => "Κ" case 36768677664 => "Ķ" case 147067 => "К" case 147249 => "𝔎" case 9312288 => "𝕂" case 9327357 => "𝒦"
    case _ => ""
  }

  function ShortLargeL(code: uint64): string {
    match code
    case 9644884 => "Љ" case 2440 => "<" case 37729176350 => "Ĺ" case 37731600397 => "Λ" case 9506644 => "⟪" case 594396868753992156 => "ℒ" case 9506907 => "↞"
    case 37760169965 => "Ľ" case 37761114207 => "Ļ" case 151036 => "Л" case 9450009973008950 => "←" case 9450010050261561 => "⌊" case 2380954968257 => "⊣"
    case 595350648932211414 => "↼" case 9450009563431964 => "⇐" case 150013046922814 => "⪡" case 9450822083132435 => "≲" case 151218 => "𝔏" case 2406 => "⋘"
    case 597082897236921692 => "⇚" case 37919644391 => "Ŀ" case 9562335 => "𝕃" case 9577404 => "ℒ" case 152027 => "↰" case 38016968231 => "Ł" case 2414 => "≪"
    case _ => ""
  }

  function ShortLargeM(code: uint64): string {
    match code
    case 154870 => "⤅" case 155005 => "М" case 9698532670252005 => "ℳ" case 155187 => "𝔐" case 9714422736241354 => "∓" case 9812382 => "𝕄" case 9827451 => "ℳ"
    case 2478 => "Μ"
    case _ => ""
  }

  function ShortLargeN(code: uint64): string {
    match code
    case 10144978 => "Њ" case 39714049436 => "Ń" case 39745043051 => "Ň" case 39745987293 => "Ņ" case 158974 => "Н" case 2506274127572 => "\n" case 159156 => "𝔑"
    case 2516272240178 => "\U{2060}" case 10062429 => "ℕ" case 159725 => "⫬" case 9986595505920385 => "≭" case 629155632810792233 => "∉" case 158517419506689 => "≠"
    case 9986597536263535 => "∄" case 629155763809474311 => "≯" case 2516151218572 => "≮" case 9986611381364981 => "⊂\U{20D2}" case 158517653765189 => "≁"
    case 10077498 => "𝒩" case 40014819248 => "Ñ" case 2541 => "Ν"
    case _ => ""
  }

  function ShortLargeO(code: uint64): string {
    match code
    case 653671060 => "Œ" case 40706485979 => "Ó" case 646658400 => "Ô" case 162943 => "О" case 40753457895 => "Ő" case 163125 => "𝔒" case 40804675196 => "Ò"
    case 649126188 => "Ō" case 649142299 => "Ω" case 2576507864819 => "Ο" case 10312476 => "𝕆" case 2601 => "⩔" case 10327545 => "𝒪" case 40992210260 => "Ø"
    case 41007255791 => "Õ" case 41007259837 => "⨷" case 10336107 => "Ö" case 2585380571379 => "\U{203E}" case 10261375491986771 => "⏞"
    case _ => ""
  }

  function ShortLargeP(code: uint64): string {
    match code
    case 165517891519395 => "∂" case 166912 => "П" case 167094 => "𝔓" case 167211 => "Φ" case 2655 => "Π" case 10471143005419402 => "±" case 10562523 => "ℙ"
    case 2664 => "⪻" case 166567620592819 => "≺" case 666161753 => "\U{2033}" case 2644088328713 => "∏" case 661147098893437856 => "∷" case 10577592 => "𝒫"
    case 167904 => "Ψ"
    case _ => ""
  }

  function ShortLargeQ(code: uint64): string {
    match code
    case 10941193 => "\"" case 171063 => "𝔔" case 10812570 => "ℚ" case 10827639 => "𝒬"
    case _ => ""
  }

  function ShortLargeR(code: uint64): string {
    match code
    case 700136721 => "⤐" case 176622 => "®" case 43683795608 => "Ŕ" case 11006926 => "⟫" case 11007189 => "↠" case 43687534413 => "⤖" case 43714789223 => "Ř"
    case 43715733465 => "Ŗ" case 174850 => "Р" case 2777 => "ℜ" case 175032 => "ℜ" case 175155 => "Ρ" case 690149318255101805 => "→" case 690149318332354416 => "⌋"
    case 173884937906552 => "⊢" case 690149317845524819 => "⇒" case 11062617 => "ℝ" case 11077686 => "ℛ" case 175841 => "↱"
    case _ => ""
  }

  function ShortLargeS(code: uint64): string {
    match code
    case 45202631632 => "Щ" case 11387275 => "Ш" case 45313700128 => "Ь" case 44676232151 => "Ś" case 2838 => "⪼" case 44707225766 => "Š" case 44708170008 => "Ş"
    case 709670244 => "Ŝ" case 178819 => "С" case 179001 => "𝔖" case 711162271 => "Σ" case 11312664 => "𝕊" case 11320742 => "√" case 44932700867 => "□"
    case 11327733 => "𝒮" case 11331576 => "⋆" case 179930 => "⋐" case 44991032456 => "⋐" case 178570148147767 => "≻" case 178570237176218 => "∋" case 179941 => "∑"
    case 179944 => "⋑" case 178583084634989 => "⊃" case 44994533114 => "⋑"
    case _ => ""
  }

  function ShortLargeT(code: uint64): string {
    match code
    case 733303345 => "Þ" case 735747358 => "™" case 736023481 => "Ћ" case 11680981 => "Ц" case 182639 => "\t" case 182658 => "Τ" case 45699662309 => "Ť"
    case 45700606551 => "Ţ" case 182788 => "Т" case 182970 => "𝔗" case 11447008299113882 => "∴" case 726657688 => "Θ" case 721176347483365289 => "\U{205F}\U{200A}"
    case 11447255055938945 => "\U{2009}" case 726934514 => "∼" case 721436376554221116 => "≃" case 721436376788479616 => "≈" case 11562711 => "𝕋"
    case 11486646324721343 => "\U{20DB}" case 11577780 => "𝒯" case 45956460575 => "Ŧ"
    case _ => ""
  }

  function ShortLargeU(code: uint64): string {
    match code
    case 46661105237 => "Ú" case 11757330 => "↟" case 185212764717327 => "⥉" case 740960917 => "Ў" case 46680545525 => "Ŭ" case 741176166 => "Û" case 186757 => "У"
    case 46708077153 => "Ű" case 186939 => "𝔘" case 46759294454 => "Ù" case 743643954 => "Ū" case 186011472194811 => "_" case 738279533145388379 => "⏟"
    case 743926505 => "⋃" case 11719045230682249 => "⊎" case 744168614 => "Ų" case 11812758 => "𝕌" case 2954913491714 => "↑" case 738867253862721771 => "⤒"
    case 744572813 => "⊥" case 738941268975408662 => "↥" case 2954503914728 => "⇑" case 11816919 => "ϒ" case 2954785193780 => "Υ" case 744926623 => "Ů"
    case 11827827 => "𝒰" case 46961875049 => "Ũ" case 11836389 => "Ü"
    case _ => ""
  }

  function ShortLargeV(code: uint64): string {
    match code
    case 763648712 => "⊫" case 12010275 => "⫫" case 190726 => "В" case 757147490 => "⊩" case 47700291882 => "⫦" case 190832 => "⋁" case 47720227734 => "\U{2016}"
    case 12023255 => "\U{2016}" case 190908 => "𝔙" case 12062805 => "𝕍" case 12077874 => "𝒱" case 47984524568 => "⊪"
    case _ => ""
  }

  function ShortLargeW(code: uint64): string {
    match code
    case 772682088 => "Ŵ" case 773161646 => "⋀" case 194877 => "𝔚" case 12312852 => "𝕎" case 12327921 => "𝒲"
    case _ => ""
  }

  function ShortLargeX(code: uint64): string {
    match code
    case 198846 => "𝔛" case 3159 => "Ξ" case 12562899 => "𝕏" case 12577968 => "𝒳"
    case _ => ""
  }

  function ShortLargeY(code: uint64): string {
    match code
    case 12859774 => "Я" case 12891526 => "Ї" case 12939154 => "Ю" case 50630851409 => "Ý" case 804188010 => "Ŷ" case 202633 => "Ы" case 202815 => "𝔜" case 12812946 => "𝕐"
    case 12828015 => "𝒴" case 12836577 => "Ÿ"
    case _ => ""
  }

  function ShortLargeZ(code: uint64): string {
    match code
    case 13137604 => "Ж" case 51623287952 => "Ź" case 51654281567 => "Ž" case 206602 => "З" case 13019285 => "Ż" case 13023550 => "Ζ" case 206784 => "ℨ"
    case 13062993 => "ℤ" case 13078062 => "𝒵"
    case _ => ""
  }

  function ShortSmallA(code: uint64): string {
    match code
    case 1009024259 => "á" case 1028464547 => "ă" case 66 => "∾" case 4189 => "∾\U{333}" case 4162 => "∿" case 16539960 => "â" case 16587716 => "´" case 4183 => "а"
    case 17051398 => "æ" case 69 => "\U{2061}" case 4365 => "𝔞" case 1107213476 => "à" case 74513082811 => "ℵ" case 18774386 => "ℵ" case 18817534 => "α"
    case 19007748 => "ā" case 19008304 => "⨿" case 4804 => "&" case 4855 => "∧" case 1213983040 => "⩕" case 305869 => "⩜" case 4818581783636 => "⩘" case 305887 => "⩚"
    case 4858 => "∠" case 306059 => "⦤" case 19282163 => "∠" case 1214781124 => "∡" case 4821466281220 => "⦨" case 4821466281221 => "⦩" case 4821466281222 => "⦪"
    case 4821466281223 => "⦫" case 4821466281224 => "⦬" case 4821466281225 => "⦭" case 4821466281226 => "⦮" case 4821466281227 => "⦯" case 19282556 => "∟"
    case 76532466152 => "⊾" case 4821545367580 => "⦝" case 1214804753 => "∢" case 19282619 => "Å" case 76534390881 => "⍼" case 19532408 => "ą" case 310596 => "𝕒"
    case 79 => "≈" case 5008 => "⩰" case 1244746458 => "⩯" case 4982 => "≊" case 314122 => "≋" case 314515 => "'" case 1248557082 => "≈" case 4955523058790 => "≊"
    case 20290417 => "å" case 325665 => "𝒶" case 5186 => "*" case 20603914 => "≈" case 81776934998 => "≍" case 1309794071 => "ã" case 334227 => "ä"
    case 5380238331299 => "∳" case 21540665 => "⨑"
    case _ => ""
  }

  function ShortSmallB(code: uint64): string {
    match code
    case 659819 => "⫭" case 7943636183308 => "≌" case 500449285067576 => "\U{2035}" case 126089526352 => "∽" case 500449330091420 => "⋍" case 2005214531 => "⊽"
    case 2005218499 => "⌅" case 7958712222977 => "⌅" case 509177 => "⎵" case 8021050433120 => "⎶" case 32316487 => "≌" case 8152 => "б" case 32574921 => "\U{201E}"
    case 2064393343 => "∵" case 130056780614 => "∵" case 130218057355 => "⦰" case 32820867 => "϶" case 2068195269 => "ℬ" case 521200 => "β" case 521207 => "ℶ"
    case 130330017608 => "≬" case 8334 => "𝔟" case 2128412050 => "⋂" case 134089991031 => "◯" case 2128413310 => "⋃" case 134092971578 => "⨀" case 8447860198153 => "⨁"
    case 532215254712727 => "⨂" case 8447923424320 => "⨆" case 134094034386 => "★" case 8447954715919 => "⨄" case 2128487702 => "⋁" case 8447983438676 => "⋀"
    case 2158478114 => "⤍" case 34511348 => "␣" case 34553602 => "▒" case 34553604 => "░" case 34553730 => "▓" case 34566221 => "█" case 8825 => "=\U{20E5}"
    case 139024215562 => "≡\U{20E5}" case 556625 => "⌐" case 560643 => "𝕓" case 8903 => "⊥" case 2226248779 => "⊥" case 2226998534 => "⋈" case 35353811 => "╗"
    case 35353817 => "╔" case 35353785 => "╖" case 35353791 => "╓" case 561175 => "═" case 35354055 => "╦" case 35354072 => "╩" case 35354029 => "╤" case 35354046 => "╧"
    case 35354882 => "╝" case 35354888 => "╚" case 35354856 => "╜" case 35354862 => "╙" case 561189 => "║" case 35354941 => "╬" case 35354945 => "╣" case 35354951 => "╠"
    case 35354915 => "╫" case 35354919 => "╢" case 35354925 => "╟" case 2227177536 => "⧉" case 35352173 => "╕" case 35352179 => "╒" case 35352147 => "┐"
    case 35352153 => "┌" case 561149 => "─" case 35352417 => "╥" case 35352434 => "╨" case 35352391 => "┬" case 35352408 => "┴" case 8839839384325 => "⊟"
    case 140315673349 => "⊞" case 8839949650075 => "⊠" case 35353244 => "╛" case 35353250 => "╘" case 35353218 => "┘" case 35353224 => "└" case 561163 => "│"
    case 35353303 => "╪" case 35353307 => "╡" case 35353313 => "╞" case 35353277 => "┼" case 35353281 => "┤" case 35353287 => "├" case 2241457853 => "\U{2035}"
    case 36028004 => "˘" case 2273935437 => "¦" case 575712 => "𝒷" case 36277488 => "\U{204F}" case 576085 => "∽" case 36293360 => "⋍" case 576462 => "\\"
    case 36317108 => "⧅" case 9080985481094 => "⟈" case 584211 => "\U{2022}" case 2318733794 => "\U{2022}" case 584278 => "≎" case 36809545 => "⪮" case 36809519 => "≏"
    case 2318999714 => "≏"
    case _ => ""
  }

  function ShortSmallC(code: uint64): string {
    match code
    case 2993897345 => "ć" case 11986 => "∩" case 2997068197 => "⩄" case 11895380424412 => "⩉" case 2997075328 => "⩋" case 2997076588 => "⩇" case 2997080183 => "⩀"
    case 755137 => "∩\U{FE00}" case 47580707 => "\U{2041}" case 47581331 => "ˇ" case 48014020 => "⩍" case 3024890960 => "č" case 3025835202 => "ç" case 48045882 => "ĉ"
    case 48093400 => "⩌" case 190882705810 => "⩐" case 766982 => "ċ" case 48525573 => "¸" case 192741559564 => "⦲" case 770888 => "¢" case 765057505042676 => "·"
    case 12303 => "𝔠" case 782107 => "ч" case 49279304 => "✓" case 776294957274869 => "✓" case 12420 => "χ" case 12492 => "○" case 787027 => "⧃" case 786999 => "ˆ"
    case 3123599363 => "≗" case 12397567574744 => "®" case 12397567574745 => "Ⓢ" case 49205945703989486 => "⊛" case 787001 => "≗" case 12397615350203 => "⨐"
    case 3123639292 => "⫯" case 196790752197 => "⧂" case 50342941 => "♣" case 12588101452163 => "♣" case 51058175 => ":" case 3216665030 => "≔" case 202649896907 => "≔"
    case 51062005 => "," case 3216906335 => "@" case 810511 => "∁" case 3216918551 => "∘" case 50675998290193478 => "∁" case 804380925284830 => "ℂ" case 810565 => "≅"
    case 202679363396 => "⩭" case 3217141325 => "∮" case 810690 => "𝕔" case 3217677187 => "∐" case 810709 => "©" case 3217705236 => "℗" case 51764850 => "↵"
    case 51820480 => "✗" case 825759 => "𝒸" case 826877 => "⫏" case 52093256 => "⫑" case 826891 => "⫐" case 52094138 => "⫒" case 52276664 => "⋯" case 208475008509 => "⤸"
    case 208475008515 => "⤵" case 52530741 => "⋞" case 52530915 => "⋟" case 3311127495 => "↶" case 208601032201 => "⤽" case 13246 => "∪" case 13145850467332 => "⩈"
    case 3312134548 => "⩆" case 3312135808 => "⩊" case 3312139403 => "⊍" case 52574337 => "⩅" case 834517 => "∪\U{FE00}" case 3312627777 => "↷" case 208695549964 => "⤼"
    case 13147994696009 => "⋎" case 52184390964209159 => "⋏" case 3312694427 => "¤" case 52597508 => "⋎" case 52601476 => "⋏" case 13258199609633 => "∲"
    case 53046587 => "∱" case 3374147410 => "⌭"
    case _ => ""
  }

  function ShortSmallD(code: uint64): string {
    match code
    case 1108503 => "⇓" case 1135215 => "⥥" case 3987277578 => "\U{2020}" case 3988520810 => "ℸ" case 1005309 => "↓" case 1005362 => "\U{2010}" case 63337828 => "⊣"
    case 252252486950 => "⤏" case 63559632 => "˝" case 4017327503 => "ď" case 16090 => "д" case 256 => "ⅆ" case 254081286414 => "\U{2021}" case 64017153 => "⇊"
    case 254305126106 => "⩷" case 16198 => "°" case 64310968 => "δ" case 255265061773 => "⦱" case 4066590296 => "⥿" case 16272 => "𝔡" case 65017335 => "⇃"
    case 65017341 => "⇂" case 1035985 => "⋄" case 259045001716 => "⋄" case 65267074 => "♦" case 16448 => "¨" case 259136510914 => "ϝ" case 65338259 => "⋲"
    case 16465 => "÷" case 4117059833 => "÷" case 4117084296 => "⋇" case 1040092 => "ђ" case 4159592528 => "⌞" case 4159604248 => "⌍" case 4209088860 => "$"
    case 1060737 => "𝕕" case 16841 => "˙" case 66842261 => "≐" case 16713706853108 => "≑" case 16713830916487 => "∸" case 265299665923 => "∔" case 1052977430052518 => "⊡"
    case 1053159785646215 => "↓" case 16883504074544 => "⤐" case 4254110294 => "⌟" case 4254122014 => "⌌" case 1075806 => "𝒹" case 1075813 => "ѕ" case 1076556 => "⧶"
    case 4274125769 => "đ" case 68029625 => "⋱" case 1080711 => "▿" case 68084799 => "▾" case 68267952 => "⇵" case 68294664 => "⥯" case 272939331488 => "⦦"
    case 1103596 => "џ" case 17390580319683 => "⟿"
    case _ => ""
  }

  function ShortSmallE(code: uint64): string {
    match code
    case 86386250 => "⩷" case 1370270 => "≑" case 4978770431 => "é" case 4982766282 => "⩮" case 5009764046 => "ě" case 1262727 => "≖" case 79551804 => "ê"
    case 5013240890 => "≕" case 20059 => "э" case 1267076 => "ė" case 320 => "ⅇ" case 80385122 => "≒" case 20241 => "𝔢" case 322 => "⪚" case 5076959648 => "è"
    case 20305 => "⪖" case 5077221176 => "⪘" case 327 => "⪙" case 20454342714622 => "⏧" case 20613 => "ℓ" case 20620 => "⪕" case 5155985981 => "⪗" case 82019592 => "ē"
    case 82080205 => "∅" case 20523909095381 => "∅" case 5171052937 => "∅" case 1303045 => "\U{2003}" case 5171789063 => "\U{2004}" case 5171789064 => "\U{2005}"
    case 20734 => "ŋ" case 1307014 => "\U{2002}" case 82544252 => "ę" case 1310784 => "𝕖" case 1313820 => "⋕" case 5214552789 => "⧣" case 82814527 => "⩱"
    case 1314945 => "ε" case 328798101002 => "ε" case 82841557 => "ϵ" case 5230770051 => "≖" case 329539990451 => "≕" case 83091595 => "≂" case 82463311180995651 => "⪖"
    case 5235238783 => "=" case 5235255101 => "≟" case 83099542 => "≡" case 329822084118 => "⩸" case 20779888707408 => "⧥" case 83385686 => "≓" case 83270772 => "⥱"
    case 1325853 => "ℯ" case 83532539 => "≐" case 1326226 => "≂" case 21106 => "η" case 21113 => "ð" case 1334415 => "ë" case 1334733 => "€" case 1345692 => "!"
    case 84802871 => "∃"
    case _ => ""
  }

  function ShortSmallF(code: uint64): string {
    match code
    case 24028 => "ф" case 6036639404 => "♀" case 6051435649 => "ﬃ" case 96066250 => "ﬀ" case 6052185790 => "ﬄ" case 24210 => "𝔣" case 96816391 => "ﬁ"
    case 97066438 => "fj" case 1547993 => "♭" case 97566532 => "ﬂ" case 97598611 => "▱" case 1556799 => "ƒ" case 1560831 => "𝕗" case 6195419256 => "∀" case 1560962 => "⋔"
    case 98340628 => "⫙" case 24635540897750 => "⨍" case 6238437967 => "½" case 6238437968 => "⅓" case 6238437969 => "¼" case 6238437970 => "⅕" case 6238437971 => "⅙"
    case 6238437973 => "⅛" case 6238438031 => "⅔" case 6238438033 => "⅖" case 6238438095 => "¾" case 6238438096 => "⅗" case 6238438099 => "⅜" case 6238438159 => "⅘"
    case 6238438223 => "⅚" case 6238438225 => "⅝" case 6238438351 => "⅞" case 99023790 => "\U{2044}" case 99079610 => "⌢" case 1575900 => "𝒻"
    case _ => ""
  }

  function ShortSmallG(code: uint64): string {
    match code
    case 472 => "≧" case 29748 => "⪌" case 6963643517 => "ǵ" case 110573191 => "γ" case 6966111037 => "ϝ" case 27862 => "⪆" case 6983083805 => "ğ" case 111057726 => "ĝ"
    case 27997 => "г" case 1767170 => "ġ" case 446 => "≥" case 28110 => "⋛" case 28115 => "≥" case 1771262 => "≧" case 27902655718139 => "⩾" case 28117 => "⩾"
    case 111596565 => "⪩" case 7030588340 => "⪀" case 442927065435 => "⪂" case 27904405122417 => "⪄" case 1771383 => "⋛\U{FE00}" case 7030619461 => "⪔" case 28179 => "𝔤"
    case 448 => "≫" case 28231 => "⋙" case 112573074 => "ℷ" case 1790233 => "ѓ" case 453 => "≷" case 28570 => "⪒" case 28540 => "⪥" case 28549 => "⪤" case 28696 => "≩"
    case 1805974 => "⪊" case 28449442062177 => "⪊" case 28670 => "⪈" case 1806227 => "⪈" case 113792318 => "≩" case 113847376 => "⋧" case 1810878 => "𝕘"
    case 114776933 => "`" case 1825947 => "ℊ" case 1826320 => "≳" case 115058165 => "⪎" case 115058172 => "⪐" case 461 => ">" case 1829901 => "⪧" case 115284159 => "⩺"
    case 115288508 => "⋗" case 7265282364 => "⦕" case 457786318709 => "⩼" case 1816996746252831 => "⪆" case 7266620988 => "⥸" case 7266632708 => "⋗"
    case 1817000730700426 => "⋛" case 114471046114586425 => "⪌" case 457799821246 => "≷" case 7266691858 => "≳" case 1824078835883951 => "≩\U{FE00}"
    case 1838560 => "≩\U{FE00}"
    case _ => ""
  }

  function ShortSmallH(code: uint64): string {
    match code
    case 2108691 => "⇔" case 7957568383 => "\U{200A}" case 2005107 => "½" case 7958532413 => "ℋ" case 7959762241 => "ъ" case 2005497 => "↔" case 501468520851 => "⥈"
    case 126346334 => "↭" case 2008395 => "ℏ" case 126810687 => "ĥ" case 8018579917 => "♥" case 2005021852590035 => "♥" case 8021305924 => "\U{2026}"
    case 8022770861 => "⊹" case 32148 => "𝔥" case 32218539019214 => "⤥" case 32218822572512 => "⤦" case 129779514 => "⇿" case 8179117274 => "∻" case 2060925 => "𝕙"
    case 8180295624 => "\U{2015}" case 2075994 => "𝒽" case 8241804341 => "ℏ" case 8243871941 => "ħ" case 8333900580 => "\U{2043}" case 8337349202 => "\U{2010}"
    case _ => ""
  }

  function ShortSmallI(code: uint64): string {
    match code
    case 8948516603 => "í" case 570 => "\U{2063}" case 142563648 => "î" case 35935 => "и" case 2270482 => "е" case 143122341 => "¡" case 36105 => "⇔" case 36117 => "𝔦"
    case 9046705820 => "ì" case 576 => "ⅈ" case 9075992582 => "⨌" case 144063695 => "∭" case 9077230589 => "⧜" case 144087868 => "℩" case 144325321 => "ĳ"
    case 145031436 => "ī" case 145031675 => "ℑ" case 36264737025662 => "ℐ" case 36264737994365 => "ℑ" case 145032497 => "ı" case 2302971 => "⊷" case 145091083 => "Ƶ"
    case 581 => "∈" case 9153225590 => "℅" case 145301702 => "∞" case 36332254759946 => "⧝" case 9156237887 => "ı" case 36623 => "∫" case 9157483263 => "⊺"
    case 36346084050421 => "ℤ" case 36346086791922 => "⊺" case 36346192871825 => "⨗" case 576924763846 => "⨼" case 2310172 => "ё" case 145556096 => "į" case 2310972 => "𝕚"
    case 2311219 => "ι" case 145849792 => "⨼" case 9205001273 => "¿" case 2326041 => "𝒾" case 2326415 => "∈" case 146564176 => "⋹" case 581713108346 => "⋵"
    case 146564164 => "⋴" case 9233542354 => "⋳" case 146564167 => "∈" case 587 => "\U{2062}" case 9249286415 => "ĩ" case 147071509 => "і" case 2334603 => "ï"
    case _ => ""
  }

  function ShortSmallJ(code: uint64): string {
    match code
    case 158316609 => "ĵ" case 39904 => "й" case 40086 => "𝔧" case 160785458 => "ȷ" case 2561019 => "𝕛" case 2576088 => "𝒿" case 10224993580 => "ј" case 162824470 => "є"
    case _ => ""
  }

  function ShortSmallK(code: uint64): string {
    match code
    case 173597131 => "κ" case 10936619275 => "ϰ" case 10965327546 => "ķ" case 43873 => "к" case 44055 => "𝔨" case 11031593720 => "ĸ" case 2782483 => "х"
    case 2790421 => "ќ" case 2811066 => "𝕜" case 2826135 => "𝓀"
    case _ => ""
  }

  function ShortSmallL(code: uint64): string {
    match code
    case 195791922 => "⇚" case 3108879 => "⇐" case 12339573951 => "⤛" case 196041969 => "⤎" case 787 => "≦" case 49588 => "⪋" case 3135591 => "⥢" case 11925826232 => "ĺ"
    case 47335462225150 => "⦴" case 11926813325 => "ℒ" case 11928250279 => "λ" case 3005422 => "⟨" case 189341590 => "⦑" case 11928520679 => "⟨" case 47707 => "⪅"
    case 189354390 => "«" case 3005685 => "←" case 189358157 => "⇤" case 751562525530 => "⤟" case 11929564162 => "⤝" case 11929564280 => "↩" case 11929564537 => "↫"
    case 11929564785 => "⤹" case 751562593186 => "⥳" case 11929565037 => "↢" case 47711 => "⪫" case 11929996965 => "⤙" case 3005798 => "⪭" case 189365293 => "⪭\U{FE00}"
    case 189540747 => "⤌" case 189544709 => "❲" case 11945249447 => "{" case 11945249453 => "[" case 189607766 => "⦋" case 752553279580 => "⦏" case 752553279597 => "⦍"
    case 11956819847 => "ľ" case 11957764089 => "ļ" case 189806097 => "⌈" case 3013796 => "{" case 47842 => "л" case 3016630 => "⤶" case 190104531 => "\U{201C}"
    case 11976585471 => "\U{201E}" case 754536357999 => "⥧" case 47536061131521 => "⥋" case 3017645 => "↲" case 761 => "≤" case 2997959276476418 => "←" case 47950 => "⋚"
    case 47960 => "≤" case 3021497 => "≦" case 47597558913974 => "⩽" case 47962 => "⩽" case 190361370 => "⪨" case 11992771055 => "⩿" case 755544576480 => "⪁"
    case 47599308318258 => "⪃" case 3021613 => "⋚\U{FE00}" case 11992782331 => "⪓" case 188922578610826707 => "⪅" case 755548283216 => "⋖" case 2998771152287040 => "⋚"
    case 188922582596532537 => "⪋" case 755548295436 => "≶" case 755548342366 => "≲" case 12006082640 => "⥼" case 12006817344 => "⌊" case 48024 => "𝔩" case 763 => "≶"
    case 48100 => "⪑" case 191041015 => "↽" case 191041032 => "↼" case 12035585028 => "⥪" case 191044613 => "▄" case 3040468 => "љ" case 768 => "≪" case 192041217 => "⇇"
    case 48021267857301 => "⌞" case 12100279531 => "⥫" case 192116619 => "◺" case 12116294273 => "ŀ" case 12117862280 => "⎰" case 190892211900473543 => "⎰"
    case 48541 => "≨" case 3056209 => "⪉" case 48144345258012 => "⪉" case 48515 => "⪇" case 3056462 => "⪇" case 192557123 => "≨" case 192612181 => "⋦"
    case 192791095 => "⟬" case 192791358 => "⇽" case 192795320 => "⟦" case 191383702901227950 => "⟼" case 192849822 => "⦅" case 3061113 => "𝕝" case 12149582653 => "⨭"
    case 765485936227 => "⨴" case 12151289198 => "∗" case 12151292031 => "_" case 48599 => "◊" case 765579457886 => "◊" case 3061743 => "⧫" case 3064149 => "("
    case 12161608157 => "⦓" case 193541499 => "⇆" case 48396408870555 => "⌟" case 193568211 => "⇋" case 12194797297 => "⥭" case 48775 => "\U{200E}" case 193616901 => "⊿"
    case 12208863633 => "\U{2039}" case 3076182 => "𝓁" case 48833 => "↰" case 3076555 => "≲" case 193822970 => "⪍" case 193822972 => "⪏" case 3077048 => "["
    case 193855236 => "\U{2018}" case 12212879886 => "\U{201A}" case 12213618113 => "ł" case 776 => "<" case 3080136 => "⪦" case 194048964 => "⩹" case 194053313 => "⋖"
    case 12226369874 => "⋋" case 12226600090 => "⋉" case 12227303421 => "⥶" case 770403829754 => "⩻" case 12228965361 => "⦖" case 3081087 => "◃" case 194108486 => "⊴"
    case 194108487 => "◂" case 48598692868737 => "⥊" case 771412030029 => "⥦" case 3064857737221556 => "≨\U{FE00}" case 3088795 => "≨\U{FE00}"
    case _ => ""
  }

  function ShortSmallM(code: uint64): string {
    match code
    case 212409938 => "∺" case 3254787 => "¯" case 3255341 => "♂" case 3255356 => "✠" case 813992022779 => "✠" case 51676 => "↦" case 12921505458 => "↦"
    case 203551971542222324 => "↧" case 203551971544181945 => "↤" case 51285455164141 => "↥" case 12921972858 => "▮" case 12952737064 => "⨩" case 51811 => "м"
    case 205793855 => "\U{2014}" case 51993 => "𝔪" case 52116 => "℧" case 207051972 => "µ" case 52168 => "∣" case 13044457082 => "*" case 13044464388 => "⫰"
    case 13044468737 => "·" case 207095824 => "−" case 13047036914 => "⊟" case 13047036916 => "∸" case 821963325729 => "⨪" case 3298444 => "⫛" case 3298509 => "\U{2026}"
    case 13126266235 => "∓" case 13138990282 => "⊧" case 3311160 => "𝕞" case 835 => "∓" case 3326229 => "𝓂" case 13206046726 => "∾" case 840 => "μ"
    case 52531968455395 => "⊸" case 210091156 => "⊸"
    case _ => ""
  }

  function ShortSmallN(code: uint64): string {
    match code
    case 57652 => "⋙\U{338}" case 57665 => "≫\U{20D2}" case 3632917 => "≫\U{338}" case 228323407759385486 => "⇍" case 57972 => "⋘\U{338}" case 57980 => "≪\U{20D2}"
    case 3652762 => "≪\U{338}" case 14657760314 => "⊯" case 14651259092 => "⊮" case 220800196 => "∇" case 13910699318 => "ń" case 3505516 => "∠\U{20D2}" case 55645 => "≉"
    case 3505666 => "⩰\U{338}" case 220855576 => "≋\U{338}" case 220855969 => "ŉ" case 876577588008 => "≉" case 220872222 => "♮" case 876641849193 => "♮"
    case 55228436499178 => "ℕ" case 3509809 => "\U{A0}" case 221125732 => "≎\U{338}" case 13930921121 => "≏\U{338}" case 3512644 => "⩃" case 13941692933 => "ň"
    case 13942637175 => "ņ" case 221352019 => "≇" case 55348408311734 => "⩭\U{338}" case 3513904 => "⩂" case 55780 => "н" case 221546816 => "\U{2013}" case 887 => "≠"
    case 221900004 => "⇗" case 13973198411 => "⤤" case 221796810 => "↗" case 880311539858 => "↗" case 221808530 => "≐\U{338}" case 13977211144 => "≢"
    case 13977647226 => "⤨" case 221867680 => "≂\U{338}" case 13978914473 => "∄" case 880671611818 => "∄" case 55962 => "𝔫" case 56038 => "≧\U{338}" case 56012 => "≱"
    case 3528773 => "≱" case 222312716 => "≧\U{338}" case 3502083579463433 => "⩾\U{338}" case 3528775 => "⩾\U{338}" case 222367774 => "≵" case 56027 => "≯"
    case 3529719 => "≯" case 222650145 => "⇎" case 222546951 => "↮" case 222605415 => "⫲" case 891 => "∋" case 56152 => "⋼" case 3537580 => "⋺" case 56155 => "∋"
    case 3540562 => "њ" case 223650333 => "⇍" case 56353 => "≦\U{338}" case 223547139 => "↚" case 3548556 => "\U{2025}" case 56327 => "≰" case 221871357472429940 => "↚"
    case 3548618 => "≰" case 223562951 => "≦\U{338}" case 3521778482659268 => "⩽\U{338}" case 3548620 => "⩽\U{338}" case 223563079 => "≮" case 223618009 => "≴"
    case 56342 => "≮" case 223622541 => "⋪" case 14088220088 => "⋬" case 3552826 => "∤" case 3561207 => "𝕟" case 56531 => "¬" case 224372120 => "∉"
    case 14135443591 => "⋹\U{338}" case 56103575506481 => "⋵\U{338}" case 890532945667 => "∉" case 890532945668 => "⋷" case 890532945669 => "⋶" case 224372430 => "∌"
    case 890534176057 => "∌" case 890534176058 => "⋾" case 890534176059 => "⋽" case 3564243 => "∦" case 3537285020133429 => "∦" case 14146481676 => "⫽\U{20E5}"
    case 224547329 => "∂\U{338}" case 891447347216 => "⨔" case 56592 => "⊀" case 14150673059 => "⋠" case 3565301 => "⪯\U{338}" case 224613966 => "⊀"
    case 891492831386 => "⪯\U{338}" case 225150615 => "⇏" case 225047421 => "↛" case 14177987526 => "⤳\U{338}" case 14177987546 => "↝\U{338}" case 225122823 => "⋫"
    case 14182737854 => "⋭" case 56766 => "⊁" case 14194181237 => "⋡" case 3576263 => "⪰\U{338}" case 3576276 => "𝓃" case 3549536919061690 => "∤" case 3576649 => "≁"
    case 225328892 => "≄" case 14195720213 => "≄" case 225344515 => "∤" case 225355932 => "∦" case 894457959953 => "⋢" case 894457960835 => "⋣" case 3577394 => "⊄"
    case 225375853 => "⫅\U{338}" case 225375827 => "⊈" case 894516713264 => "⊂\U{20D2}" case 3550336834945148 => "⊈" case 223671220601544341 => "⫅\U{338}"
    case 225375888 => "⊁" case 894516899804 => "⪰\U{338}" case 3577408 => "⊅" case 225376735 => "⫆\U{338}" case 225376709 => "⊉" case 894520213922 => "⊃\U{20D2}"
    case 3550350729056750 => "⊉" case 223672095930575267 => "⫆\U{338}" case 3580491 => "≹" case 14211469130 => "ñ" case 3580801 => "≸" case 903 => "ν" case 56902 => "#"
    case 14228195388 => "№" case 225845251 => "\U{2007}" case 14248183328 => "⊭" case 14249183463 => "⤄" case 3588055 => "≍\U{20D2}" case 14241682106 => "⊬"
    case 3588422 => "≥\U{20D2}" case 3588437 => ">\U{20D2}" case 897307936574 => "⧞" case 14243785623 => "⤂" case 3588737 => "≤\U{20D2}" case 3588752 => "<\U{20D2}"
    case 897356743358 => "⊴\U{20D2}" case 14245285905 => "⤃" case 897451261124 => "⊵\U{20D2}" case 226118479 => "∼\U{20D2}" case 226400850 => "⇖" case 14256751709 => "⤣"
    case 226297656 => "↖" case 898175397632 => "↖" case 14259950289 => "⤧"
    case _ => ""
  }

  function ShortSmallO(code: uint64): string {
    match code
    case 990 => "Ⓢ" case 14903135861 => "ó" case 3755891 => "⊛" case 3763197 => "⊚" case 237081414 => "ô" case 59749 => "о" case 237299777 => "⊝" case 14950107777 => "ő"
    case 3767170 => "⨸" case 3767546 => "⊙" case 14954371177 => "⦼" case 237592852 => "œ" case 237807189 => "⦿" case 59931 => "𝔬" case 3779447 => "˛"
    case 15001325078 => "ò" case 59996 => "⧁" case 238302810 => "⦵" case 60052 => "Ω" case 3787328 => "∮" case 239300100 => "↺" case 239307471 => "⦾"
    case 949813592131 => "⦻" case 239331587 => "\U{203E}" case 60311 => "⧀" case 239549202 => "ō" case 239565313 => "ω" case 950896807385 => "ο" case 3802873 => "⦶"
    case 15093643969 => "⊖" case 3811254 => "𝕠" case 3814290 => "⦷" case 240316162 => "⦹" case 240344137 => "⊕" case 963 => "∨" case 240800382 => "↻" case 60673 => "⩝"
    case 240811470 => "ℴ" case 955780725381 => "ℴ" case 3822405 => "ª" case 3822412 => "º" case 15172380600 => "⊶" case 3823110 => "⩖" case 956018758280 => "⩗"
    case 60691 => "⩛" case 3826323 => "ℴ" case 15188860142 => "ø" case 3827073 => "⊘" case 15203905673 => "õ" case 15203909719 => "⊗" case 60344317674793 => "⨶"
    case 3834885 => "ö" case 241803468 => "⌽"
    case _ => ""
  }

  function ShortSmallP(code: uint64): string {
    match code
    case 63585 => "∥" case 4005856 => "¶" case 63104096388135 => "∥" case 15899314486 => "⫳" case 252370074 => "⫽" case 4005875 => "∂" case 63718 => "п"
    case 15962263148 => "%" case 15962287009 => "." case 15962302515 => "\U{2030}" case 4021747 => "⊥" case 1005626793035 => "\U{2031}" case 63900 => "𝔭" case 64017 => "φ"
    case 4033093 => "ϕ" case 16008310667 => "ℳ" case 254108174 => "☎" case 1017 => "π" case 4007196884971298 => "⋔" case 64093 => "ϖ" case 16068326033 => "ℏ"
    case 1012304540087 => "ℎ" case 16068326548 => "ℏ" case 4049722 => "+" case 63795112989381 => "⨣" case 255132488 => "⊞" case 1012620849426 => "⨢"
    case 16073346885 => "∔" case 16073346891 => "⨥" case 255132491 => "⩲" case 16073347451 => "±" case 1012620912925 => "⨦" case 1012620917778 => "⨧" case 1021 => "±"
    case 63970700267711 => "⨕" case 4061301 => "𝕡" case 255882316 => "£" case 1026 => "≺" case 64669 => "⪳" case 4072273 => "⪷" case 256561457 => "≼" case 64643 => "⪯"
    case 4072512 => "≺" case 254627714276736090 => "⪷" case 16163800460 => "⪯" case 64154126229623 => "⪵" case 64154126284681 => "⋨" case 1018319484055 => "≾"
    case 256584767 => "\U{2032}" case 16164840340 => "ℙ" case 4073107 => "⪵" case 256603867 => "⪹" case 16166114635 => "⋨" case 4073143 => "∏" case 64164094630101 => "⌮"
    case 64164097369517 => "⌒" case 64164099167727 => "⌓" case 4073155 => "∝" case 16166353470 => "∝" case 256624213 => "≾" case 16167860742 => "⊰" case 4076370 => "𝓅"
    case 64710 => "ψ" case 16213310647 => "\U{2008}"
    case _ => ""
  }

  function ShortSmallQ(code: uint64): string {
    match code
    case 67869 => "𝔮" case 4287422 => "⨌" case 4311348 => "𝕢" case 17128005998 => "\U{2057}" case 4326417 => "𝓆" case 1083761495480 => "⨖" case 273072386 => "?"
    case 1083824300366 => "≟" case 4335113 => "\""
    case _ => ""
  }

  function ShortSmallR(code: uint64): string {
    match code
    case 290309688 => "⇛" case 4609161 => "⇒" case 18294193209 => "⤜" case 290559735 => "⤏" case 4635873 => "⥤" case 4505009 => "∽\U{331}" case 17880445490 => "ŕ"
    case 283819791 => "√" case 70969346060152 => "⦳" case 4505704 => "⟩" case 283859356 => "⦒" case 283859357 => "⦥" case 17883139937 => "⟩" case 283872156 => "»"
    case 4505967 => "→" case 17884183102 => "⥵" case 283875923 => "⇥" case 1126703538784 => "⤠" case 283875924 => "⤳" case 17884183420 => "⤞" case 17884183538 => "↪"
    case 17884183795 => "↬" case 17884184043 => "⥅" case 1126703606440 => "⥴" case 17884184295 => "↣" case 283875944 => "↝" case 17884616223 => "⤚" case 283883307 => "∶"
    case 4472002667227429 => "ℚ" case 284058513 => "⤍" case 284062475 => "❳" case 17899868705 => "}" case 17899868711 => "]" case 284125532 => "⦌"
    case 1127694292834 => "⦎" case 1127694292851 => "⦐" case 17911439105 => "ř" case 17912383347 => "ŗ" case 284323863 => "⌉" case 4514078 => "}" case 71656 => "р"
    case 4516912 => "⤷" case 1129582853487 => "⥩" case 284622297 => "\U{201D}" case 17931204729 => "\U{201D}" case 4517927 => "↳" case 4520766 => "ℜ"
    case 1130404012610 => "ℛ" case 71215454494001 => "ℜ" case 284808277 => "ℝ" case 4520900 => "▭" case 71764 => "®" case 17960701898 => "⥽" case 17961436602 => "⌋"
    case 71838 => "𝔯" case 285558781 => "⇁" case 285558798 => "⇀" case 17990204286 => "⥬" case 71961 => "ρ" case 4533565 => "ϱ" case 283670149767325421 => "→"
    case 4537456 => "˚" case 286558983 => "⇄" case 286585695 => "⇌" case 72211 => "\U{200F}" case 18072481538 => "⎱" case 284695096841596481 => "⎱" case 287106124 => "⫮"
    case 287308861 => "⟭" case 287309124 => "⇾" case 287313086 => "⟧" case 287367588 => "⦆" case 4561395 => "𝕣" case 18104201911 => "⨮" case 1140626949481 => "⨵"
    case 4564431 => ")" case 18116227100 => "⦔" case 71918145856640 => "⨒" case 288059265 => "⇉" case 18163482891 => "\U{203A}" case 4576464 => "𝓇" case 72647 => "↱"
    case 4577330 => "]" case 288373002 => "\U{2019}" case 18167499144 => "\U{2019}" case 18180989132 => "⋌" case 18181219348 => "⋊" case 4581369 => "▹"
    case 288626252 => "⊵" case 288626253 => "▸" case 72170130264696 => "⧎" case 1146458525517 => "⥨" case 1158 => "℞"
    case _ => ""
  }

  function ShortSmallS(code: uint64): string {
    match code
    case 18872882033 => "ś" case 299875164 => "\U{201A}" case 1200 => "≻" case 75631 => "⪴" case 4762879 => "⪸" case 18903875648 => "š" case 300069635 => "≽"
    case 75605 => "⪰" case 18904819890 => "ş" case 300093258 => "ŝ" case 4763713 => "⪶" case 300112045 => "⪺" case 18907129849 => "⋩" case 75044320967090 => "⨓"
    case 300132391 => "≿" case 75625 => "с" case 4767734 => "⋅" case 300367244 => "⊡" case 300367247 => "⩦" case 300664809 => "⇘" case 18935381126 => "⤥"
    case 300561615 => "↘" case 1192929050903 => "↘" case 4770947 => "§" case 4771566 => ";" case 18939901383 => "⤩" case 75173305481902 => "∖" case 300636707 => "∖"
    case 4772270 => "✶" case 75807 => "𝔰" case 18955373927 => "⌢" case 301311754 => "♯" case 18983100112 => "щ" case 4782859 => "ш" case 75355995316396 => "∣"
    case 75940 => "\U{AD}" case 301585285 => "σ" case 18999872961 => "ς" case 18999872977 => "ς" case 75991 => "∼" case 19001338418 => "⩪" case 4787438 => "≃"
    case 301608611 => "≃" case 4787440 => "⪞" case 301608751 => "⪠" case 4787445 => "⪝" case 301609066 => "⪟" case 301609166 => "≆" case 1197087309073 => "⨤"
    case 1197087765318 => "⥲" case 302311944 => "←" case 19061408788 => "⨳" case 75658652225679 => "⧤" case 4803061 => "∣" case 302593352 => "⌣" case 76250 => "⪪"
    case 4803755 => "⪬" case 302636584 => "⪬\U{FE00}" case 19094168608 => "ь" case 76368 => "/" case 4811186 => "⧄" case 19095597315 => "⌿" case 4811442 => "𝕤"
    case 19108607950 => "♠" case 4778050092157586 => "♠" case 4814478 => "∥" case 303569044 => "⊓" case 19124849791 => "⊓\U{FE00}" case 303570304 => "⊔"
    case 19124929171 => "⊔\U{FE00}" case 303633794 => "⊏" case 19128929027 => "⊑" case 75922719364064 => "⊏" case 301337273155970348 => "⊑" case 303633808 => "⊐"
    case 19128929909 => "⊒" case 75922722864722 => "⊐" case 301337287050081950 => "⊒" case 76503 => "□" case 19129350749 => "□" case 19129350750 => "▪" case 4819695 => "▪"
    case 303812226 => "→" case 4826511 => "𝓈" case 19156931024 => "∖" case 19158887669 => "⌣" case 19160606625 => "⋆" case 4830354 => "☆" case 304312308 => "★"
    case 304379542 => "¯" case 76736 => "⊂" case 4834399 => "⫅" case 19187623433 => "⪽" case 4834373 => "⊆" case 1208820482372 => "⫃" case 1208822550032 => "⫁"
    case 304566097 => "⫋" case 304566071 => "⊊" case 1208823265018 => "⪿" case 1208823721263 => "⥹" case 19187682338 => "⊂" case 76155911199854 => "⊆"
    case 4797822405590819 => "⫅" case 4797822405625784 => "⊊" case 302262811554424409 => "⫋" case 19187682583 => "⫇" case 19187683328 => "⫕" case 19187683342 => "⫓"
    case 4834434 => "≻" case 302265746126821788 => "⪸" case 19187868878 => "⪰" case 76156653780665 => "⪶" case 76156653835723 => "⋩" case 1208835794389 => "≿"
    case 76747 => "∑" case 4835131 => "♪" case 76750 => "⊃" case 4835304 => "¹" case 4835305 => "²" case 4835306 => "³" case 4835281 => "⫆" case 19191124091 => "⪾"
    case 1209040833674 => "⫘" case 4835255 => "⊇" case 1209041023826 => "⫄" case 1209041833494 => "⟉" case 1209041833862 => "⫗" case 1209042762435 => "⥻"
    case 1209043091486 => "⫂" case 304621663 => "⫌" case 304621637 => "⊋" case 1209043806472 => "⫀" case 19191182996 => "⊃" case 76169805311456 => "⊇"
    case 4798697734621745 => "⫆" case 4798697734656710 => "⊋" case 302317957283372747 => "⫌" case 19191183241 => "⫈" case 19191183986 => "⫔" case 19191184000 => "⫖"
    case 305165655 => "⇙" case 19218934424 => "⤦" case 305062461 => "↙" case 1210792908677 => "↙" case 19222204446 => "⤪" case 305855683 => "ß"
    case _ => ""
  }

  function ShortSmallT(code: uint64): string {
    match code
    case 19869012785 => "⌖" case 79464 => "τ" case 5010023 => "⎴" case 19896312191 => "ť" case 19897256433 => "ţ" case 79594 => "т" case 5017781 => "\U{20DB}"
    case 19930567989 => "⌕" case 79776 => "𝔱" case 19976076597 => "∴" case 4994958012158336 => "∴" case 317080702 => "θ" case 79285078369993 => "ϑ" case 19976084248 => "ϑ"
    case 79288782815290 => "∼" case 19977061750 => "\U{2009}" case 317103334 => "≈" case 19977581056 => "∼" case 317120279 => "þ" case 317357528 => "˜"
    case 317361574 => "×" case 19993779164 => "⊠" case 79355309501997 => "⨱" case 19993779166 => "⨰" case 5037563 => "∭" case 5060791 => "⤨" case 80341 => "⊤"
    case 20089034930 => "⌶" case 20089038519 => "⫱" case 5061489 => "𝕥" case 1265610200663 => "⫚" case 5061673 => "⤩" case 20105315627 => "\U{2034}" case 319564292 => "™"
    case 79913987034152 => "▵" case 5034581183151593 => "≜" case 20134551422 => "◬" case 5072954 => "≜" case 79914174847813 => "⨺" case 1268479728325 => "⨹"
    case 319596986 => "⧍" case 1268480716088 => "⨻" case 79921000110874 => "⏢" case 5076558 => "𝓉" case 5076565 => "ц" case 319842079 => "ћ" case 20153110457 => "ŧ"
    case 320847554 => "≬"
    case _ => ""
  }

  function ShortSmallU(code: uint64): string {
    match code
    case 5359302 => "⇑" case 5386014 => "⥣" case 20857755119 => "ú" case 5256108 => "↑" case 331383931 => "ў" case 20877195407 => "ŭ" case 331599180 => "û"
    case 83563 => "у" case 331817490 => "⇅" case 20904727035 => "ű" case 331844202 => "⥮" case 20938011527 => "⥾" case 83745 => "𝔲" case 20955944336 => "ù"
    case 332817672 => "↿" case 332817678 => "↾" case 332821262 => "▀" case 21031013759 => "⌜" case 83472093609804 => "⌜" case 21031025479 => "⌏" case 333893268 => "◸"
    case 334066968 => "ū" case 84180 => "¨" case 334591628 => "ų" case 5311536 => "𝕦" case 1328892857294 => "↑" case 334861903 => "⊎" case 5315697 => "υ"
    case 334888919 => "ϒ" case 1329174136346 => "υ" case 332364310028220160 => "⇈" case 21125531525 => "⌝" case 83847234623058 => "⌝" case 21125543245 => "⌎"
    case 335349637 => "ů" case 335393550 => "◹" case 5326605 => "𝓊" case 335829962 => "⋰" case 21158524931 => "ũ" case 5331510 => "▵" case 335885136 => "▴"
    case 336068289 => "⇈" case 5335167 => "ü" case 1335838869041 => "⦧"
    case _ => ""
  }

  function ShortSmallV(code: uint64): string {
    match code
    case 5609349 => "⇕" case 5612247 => "⫨" case 353571583 => "⫩" case 354071726 => "⊨" case 21852886502 => "⦜" case 344263297680657635 => "ϵ" case 86738135018788 => "ϰ"
    case 344263859415231910 => "∅" case 21853921770 => "ϕ" case 346887648 => "ϖ" case 5464507735917861 => "∝" case 5506155 => "↕" case 21853929714 => "ϱ"
    case 86738263006942 => "ς" case 86738278502359 => "ϑ" case 87532 => "в" case 347570504 => "⊢" case 87638 => "∨" case 21913627005 => "⊻" case 347835554 => "≚"
    case 21915417526 => "⋮" case 21916877616 => "|" case 5522033 => "|" case 87714 => "𝔳" case 349646229 => "⊲" case 350142536 => "⊂\U{20D2}" case 350142550 => "⊃\U{20D2}"
    case 5561583 => "𝕧" case 350638297 => "∝" case 351146511 => "⊳" case 5576652 => "𝓋" case 22138170043 => "⫋\U{FE00}" case 22138170017 => "⊊\U{FE00}"
    case 22138225609 => "⫌\U{FE00}" case 22138225583 => "⊋\U{FE00}" case 1401464028958 => "⦚"
    case _ => ""
  }

  function ShortSmallW(code: uint64): string {
    match code
    case 363105102 => "ŵ" case 22905813501 => "⩟" case 363584660 => "∧" case 22905833597 => "≙" case 22907076712 => "℘" case 91683 => "𝔴" case 5811630 => "𝕨"
    case 1465 => "℘" case 1467 => "≀" case 23110849259 => "≀" case 5826699 => "𝓌"
    case _ => ""
  }

  function ShortSmallX(code: uint64): string {
    match code
    case 6013114 => "⋂" case 378858063 => "◯" case 6014374 => "⋃" case 379151775 => "▽" case 95652 => "𝔵" case 380179755 => "⟺" case 380076561 => "⟷" case 1521 => "ξ"
    case 381179943 => "⟸" case 381076749 => "⟵" case 6052804 => "⟼" case 6057280 => "⋻" case 381838610 => "⨀" case 6061677 => "𝕩" case 24058821169 => "⨁"
    case 24059808932 => "⨂" case 382680225 => "⟹" case 382577031 => "⟶" case 6076746 => "𝓍" case 24122047336 => "⨆" case 24153338935 => "⨄" case 383402574 => "△"
    case 6088766 => "⋁" case 24182061692 => "⋀"
    case _ => ""
  }

  function ShortSmallY(code: uint64): string {
    match code
    case 24827501291 => "ý" case 6255358 => "я" case 394611024 => "ŷ" case 99439 => "ы" case 99554 => "¥" case 99621 => "𝔶" case 6287110 => "ї" case 6311724 => "𝕪"
    case 6326793 => "𝓎" case 6334738 => "ю" case 6335355 => "ÿ"
    case _ => ""
  }

  function ShortSmallZ(code: uint64): string {
    match code
    case 25819937834 => "ź" case 25850931449 => "ž" case 103408 => "з" case 6518063 => "ż" case 25883445678 => "ℨ" case 6522328 => "ζ" case 103590 => "𝔷"
    case 6533188 => "ж" case 1634657763015 => "⇝" case 6561771 => "𝕫" case 6576840 => "𝓏" case 104653 => "\U{200D}" case 6593401 => "\U{200C}"
    case _ => ""
  }

  function Long(first: char, code: uint64, rest: string): string {
    match first
    case 'A' => LongLargeA(code, rest)
    case 'C' => LongLargeC(code, rest)
    case 'D' => LongLargeD(code, rest)
    case 'E' => LongLargeE(code, rest)
    case 'F' => LongLargeF(code, rest)
    case 'G' => LongLargeG(code, rest)
    case 'H' => LongLargeH(code, rest)
    case 'I' => LongLargeI(code, rest)
    case 'L' => LongLargeL(code, rest)
    case 'M' => LongLargeM(code, rest)
    case 'N' => LongLargeN(code, rest)
    case 'O' => LongLargeO(code, rest)
    case 'P' => LongLargeP(code, rest)
    case 'R' => LongLargeR(code, rest)
    case 'S' => LongLargeS(code, rest)
    case 'T' => LongLargeT(code, rest)
    case 'U' => LongLargeU(code, rest)
    case 'V' => LongLargeV(code, rest)
    case 'Z' => LongLargeZ(code, rest)
    case 'b' => LongSmallB(code, rest)
    case 'c' => LongSmallC(code, rest)
    case 'd' => LongSmallD(code, rest)
    case 'e' => LongSmallE(code, rest)
    case 'f' => LongSmallF(code, rest)
    case 'h' => LongSmallH(code, rest)
    case 'l' => LongSmallL(code, rest)
    case 'm' => LongSmallM(code, rest)
    case 'n' => LongSmallN(code, rest)
    case 'p' => LongSmallP(code, rest)
    case 'q' => LongSmallQ(code, rest)
    case 'r' => LongSmallR(code, rest)
    case 's' => LongSmallS(code, rest)
    case 't' => LongSmallT(code, rest)
    case 'u' => LongSmallU(code, rest)
    case 'v' => LongSmallV(code, rest)
    case _ => ""
  }

  function LongLargeA(code: uint64, rest: string): string {
    match code
    case 426147274011901826 => (if rest == "ion" then "\U{2061}" else "")
    case _ => ""
  }

  function LongLargeC(code: uint64, rest: string): string {
    match code
    case 453692372598378969 => (if rest == "ferentialD" then "ⅅ" else "") case 455685113790971967 => (if rest == "s" then "⊖" else "")
    case 455685113792722217 => (if rest == "s" then "⊗" else "") case 456417763473511505 => (if rest == "ontourIntegral" then "∲" else "")
    case 456418757992442389 => (if rest == "DoubleQuote" then "\U{201D}" else if rest == "Quote" then "\U{2019}" else "")
    case 457159358673767189 => (if rest == "egral" then "∮" else "") case 457186561107339498 => (if rest == "ckwiseContourIntegral" then "∳" else "")
    case _ => ""
  }

  function LongLargeD(code: uint64, rest: string): string {
    match code
   
    case 471251971289839447 => (if rest == "lAcute" then "´" else if rest == "lDot" then "˙" else if rest == "lDoubleAcute" then "˝" else if rest == "lGrave" then "`" else if rest == "lTilde" then "˜" else "")
    case 471271840999913718 => (if rest == "alD" then "ⅆ" else "") case 472819617045369551 => (if rest == "ourIntegral" then "∯" else "")
    case 472819617045620159 => (if rest == "Arrow" then "⇓" else "")
    case 472819617047579780 => (if rest == "Arrow" then "⇐" else if rest == "RightArrow" then "⇔" else if rest == "Tee" then "⫤" else "")
    case 472819617047619961 => (if rest == "LeftArrow" then "⟸" else if rest == "LeftRightArrow" then "⟺" else if rest == "RightArrow" then "⟹" else "")
    case 472819617049095989 => (if rest == "tArrow" then "⇒" else if rest == "tTee" then "⊨" else "") case 472819617049875183 => (if rest == "row" then "⇑" else "")
    case 472819617049875369 => (if rest == "wnArrow" then "⇕" else "") case 472819617050081006 => (if rest == "icalBar" then "∥" else "")
    case 472828260377261089 => (if rest == "ar" then "⤓" else "") case 472828260377261108 => (if rest == "pArrow" then "⇵" else "")
    case 472828271086295154 => (if rest == "ghtVector" then "⥐" else "") case 472828271086295276 => (if rest == "eVector" then "⥞" else "")
    case 472828271086295402 => (if rest == "ctor" then "↽" else if rest == "ctorBar" then "⥖" else "") case 472828277104127200 => (if rest == "eeVector" then "⥟" else "")
    case 472828277104127202 => (if rest == "ector" then "⇁" else if rest == "ectorBar" then "⥗" else "") case 472828279025563605 => (if rest == "ow" then "↧" else "")
    case _ => ""
  }

  function LongLargeE(code: uint64, rest: string): string {
    match code
    case 487938563689269306 => (if rest == "Square" then "◻" else "") case 487938563734596138 => (if rest == "mallSquare" then "▫" else "")
    case 488950180483546047 => (if rest == "m" then "⇌" else "") case 490667953108105837 => (if rest == "lE" then "ⅇ" else "")
    case _ => ""
  }

  function LongLargeF(code: uint64, rest: string): string {
    match code
    case 502563478127924883 => (if rest == "lSquare" then "◼" else "") case 502563478128644356 => (if rest == "SmallSquare" then "▪" else "")
    case _ => ""
  }

  function LongLargeG(code: uint64, rest: string): string {
    match code
    case 520402448579810223 => (if rest == "al" then "≥" else if rest == "alLess" then "⋛" else "") case 520402448579814435 => (if rest == "lEqual" then "≧" else "")
    case 520402448579818208 => (if rest == "ater" then "⪢" else "") case 520402448579837248 => (if rest == "s" then "≷" else "")
    case 520402448579865454 => (if rest == "ntEqual" then "⩾" else "") case 520402448579869245 => (if rest == "de" then "≳" else "")
    case _ => ""
  }

  function LongLargeH(code: uint64, rest: string): string {
    match code
    case 533830481421028660 => (if rest == "ce" then "ℋ" else "") case 535343508443292330 => (if rest == "Line" then "─" else "")
    case 536813189858191953 => (if rest == "mp" then "≎" else "")
    case _ => ""
  }

  function LongLargeI(code: uint64, rest: string): string {
    match code
    case 550736786808350928 => (if rest == "on" then "⋂" else "") case 550744915697829686 => (if rest == "omma" then "\U{2063}" else "")
    case 550744915697829703 => (if rest == "imes" then "\U{2062}" else "")
    case _ => ""
  }

  function LongLargeL(code: uint64, rest: string): string {
    match code
    case 595350628233788476 => (if rest == "racket" then "⟨" else "") case 595350628299563878 => (if rest == "ar" then "⇤" else "")
    case 595350628299563894 => (if rest == "ightArrow" then "⇆" else "") case 595350630077385245 => (if rest == "g" then "⌈" else "")
    case 595350631230312452 => (if rest == "Bracket" then "⟦" else "") case 595350631230862316 => (if rest == "eVector" then "⥡" else "")
    case 595350631230862442 => (if rest == "ctor" then "⇃" else if rest == "ctorBar" then "⥙" else "") case 595350645026429970 => (if rest == "rrow" then "↔" else "")
    case 595350645026429991 => (if rest == "ector" then "⥎" else "") case 595350646947866394 => (if rest == "ow" then "↤" else "")
    case 595350646947948909 => (if rest == "tor" then "⥚" else "")
    case 595350647153551618 => (if rest == "le" then "⊲" else if rest == "leBar" then "⧏" else if rest == "leEqual" then "⊴" else "")
    case 595350648119789366 => (if rest == "Vector" then "⥑" else "") case 595350648123749328 => (if rest == "ector" then "⥠" else "")
    case 595350648124249268 => (if rest == "or" then "↿" else if rest == "orBar" then "⥘" else "") case 595350648932211414 => (if rest == "Bar" then "⥒" else "")
    case 595350619223079826 => (if rest == "rrow" then "⇔" else "") case 595401776479057938 => (if rest == "reater" then "⋚" else "")
    case 595401777532300742 => (if rest == "ual" then "≦" else "") case 595401778475683709 => (if rest == "r" then "≶" else "")
    case 595401790289455894 => (if rest == "qual" then "⩽" else "") case 597862895850856710 => (if rest == "row" then "⟵" else "")
    case 597862895850857772 => (if rest == "ghtArrow" then "⟷" else "") case 597862901868689799 => (if rest == "rrow" then "⟶" else "")
    case 597862870047504954 => (if rest == "row" then "⟸" else "") case 597862870047506016 => (if rest == "ghtarrow" then "⟺" else "")
    case 597862876065339655 => (if rest == "rrow" then "⟹" else "") case 597898202300415603 => (if rest == "rrow" then "↙" else "")
    case 597898202395936763 => (if rest == "Arrow" then "↘" else "")
    case _ => ""
  }

  function LongLargeM(code: uint64, rest: string): string {
    match code
    case 610975870709984832 => (if rest == "e" then "\U{205F}" else "")
    case _ => ""
  }

  function LongLargeN(code: uint64, rest: string): string {
    match code
    case 626621000559497753 => (if rest == "diumSpace" then "\U{200B}" else "")
    case 626621000559498197 => (if rest == "ickSpace" then "\U{200B}" else if rest == "inSpace" then "\U{200B}" else "")
    case 626621000559498320 => (if rest == "ryThinSpace" then "\U{200B}" else "") case 626669441311196746 => (if rest == "terGreater" then "≫" else "")
    case 626669441312396284 => (if rest == "Less" then "≪" else "") case 629131817308092791 => (if rest == "gSpace" then "\U{A0}" else "")
    case 629155510881425834 => (if rest == "nt" then "≢" else "") case 629155573513923756 => (if rest == "erticalBar" then "∦" else "")
    case 629155638022051548 => (if rest == "lde" then "≂\U{338}" else "")
    case 629155763809474311 => (if rest == "Equal" then "≱" else if rest == "FullEqual" then "≧\U{338}" else if rest == "Greater" then "≫\U{338}" else if rest == "Less" then "≹" else if rest == "SlantEqual" then "⩾\U{338}" else if rest == "Tilde" then "≵" else "")
    case 629155829440100867 => (if rest == "nHump" then "≎\U{338}" else "") case 629155829440104960 => (if rest == "al" then "≏\U{338}" else "")
    case 629156063545918155 => (if rest == "angle" then "⋪" else if rest == "angleBar" then "⧏\U{338}" else if rest == "angleEqual" then "⋬" else "")
    case 629156063750397015 => (if rest == "al" then "≰" else "") case 629156063750405000 => (if rest == "ater" then "≸" else "")
    case 629156063750424040 => (if rest == "s" then "≪\U{338}" else "") case 629156063750452246 => (if rest == "ntEqual" then "⩽\U{338}" else "")
    case 629156063750456037 => (if rest == "de" then "≴" else "") case 629156188797547479 => (if rest == "reaterGreater" then "⪢\U{338}" else "")
    case 629156188797547484 => (if rest == "essLess" then "⪡\U{338}" else "")
    case 629156326521434675 => (if rest == "s" then "⊀" else if rest == "sEqual" then "⪯\U{338}" else if rest == "sSlantEqual" then "⋠" else "")
    case 629156438935117007 => (if rest == "Element" then "∌" else "")
    case 629156442669328557 => (if rest == "iangle" then "⋫" else if rest == "iangleBar" then "⧐\U{338}" else if rest == "iangleEqual" then "⋭" else "")
    case 629156513351103741 => (if rest == "ubset" then "⊏\U{338}" else if rest == "ubsetEqual" then "⋢" else if rest == "uperset" then "⊐\U{338}" else if rest == "upersetEqual" then "⋣" else "")
    case 629156517025993834 => (if rest == "qual" then "⊈" else "")
    case 629156517037745071 => (if rest == "s" then "⊁" else if rest == "sEqual" then "⪰\U{338}" else if rest == "sSlantEqual" then "⋡" else if rest == "sTilde" then "≿\U{338}" else "")
    case 629156517243086138 => (if rest == "t" then "⊃\U{20D2}" else if rest == "tEqual" then "⊉" else "") case 629156567794037111 => (if rest == "ual" then "≄" else "")
    case 629156567794037178 => (if rest == "llEqual" then "≇" else "") case 629156567794038048 => (if rest == "lde" then "≉" else "")
    case 629156688969827971 => (if rest == "lBar" then "∤" else "")
    case _ => ""
  }

  function LongLargeO(code: uint64, rest: string): string {
    match code
    case 644977472263535847 => (if rest == "oubleQuote" then "\U{201C}" else "") case 644977472263535860 => (if rest == "uote" then "\U{2018}" else "")
    case 646466655995166956 => (if rest == "t" then "⎴" else "") case 646466669625737162 => (if rest == "hesis" then "⏜" else "")
    case _ => ""
  }

  function LongLargeP(code: uint64, rest: string): string {
    match code
    case 660378860444241111 => (if rest == "ane" then "ℌ" else "") case 661106886132900581 => (if rest == "ual" then "⪯" else "")
    case 661106886132901458 => (if rest == "antEqual" then "≼" else "") case 661106886132901518 => (if rest == "lde" then "≾" else "")
    case 661147098893437856 => (if rest == "al" then "∝" else "")
    case _ => ""
  }

  function LongLargeR(code: uint64, rest: string): string {
    match code
    case 689215590159016604 => (if rest == "ment" then "∋" else "") case 689215590159016935 => (if rest == "ilibrium" then "⇋" else "")
    case 689215590159080386 => (if rest == "quilibrium" then "⥯" else "") case 690149318254057751 => (if rest == "Bracket" then "⟩" else "")
    case 690149318255101805 => (if rest == "Bar" then "⇥" else if rest == "LeftArrow" then "⇄" else "") case 690149318283321192 => (if rest == "ng" then "⌉" else "")
    case 690149318301621624 => (if rest == "eBracket" then "⟧" else "") case 690149318301630352 => (if rest == "eeVector" then "⥝" else "")
    case 690149318301630354 => (if rest == "ector" then "⇂" else if rest == "ectorBar" then "⥕" else "") case 690149318551106607 => (if rest == "row" then "↦" else "")
    case 690149318551107917 => (if rest == "ctor" then "⥛" else "")
    case 690149318554371452 => (if rest == "gle" then "⊳" else if rest == "gleBar" then "⧐" else if rest == "gleEqual" then "⊵" else "")
    case 690149318569708559 => (if rest == "nVector" then "⥏" else "") case 690149318569771415 => (if rest == "Vector" then "⥜" else "")
    case 690149318569779351 => (if rest == "tor" then "↾" else if rest == "torBar" then "⥔" else "")
    case 690149318582604147 => (if rest == "r" then "⇀" else if rest == "rBar" then "⥓" else "") case 691693758052449147 => (if rest == "es" then "⥰" else "")
    case 692390523691525758 => (if rest == "w" then "⇛" else "") case 693146704527234410 => (if rest == "d" then "⧴" else "")
    case _ => ""
  }

  function LongLargeS(code: uint64, rest: string): string {
    match code
    case 705567113758352061 => (if rest == "rrow" then "↓" else "") case 705567113881808184 => (if rest == "rrow" then "←" else "")
    case 705567113977329344 => (if rest == "Arrow" then "→" else "") case 705567114026418564 => (if rest == "ow" then "↑" else "")
    case 706752363832961934 => (if rest == "e" then "∘" else "") case 707823084391325663 => (if rest == "rsection" then "⊓" else "")
    case 707823084393852796 => (if rest == "et" then "⊏" else if rest == "etEqual" then "⊑" else "")
    case 707823084393853664 => (if rest == "rset" then "⊐" else if rest == "rsetEqual" then "⊒" else "") case 707823084394325544 => (if rest == "n" then "⊔" else "")
    case 708741979636922470 => (if rest == "l" then "⊆" else "") case 708744917998489193 => (if rest == "ual" then "⪰" else "")
    case 708744917998490070 => (if rest == "antEqual" then "≽" else "") case 708744917998490130 => (if rest == "lde" then "≿" else "")
    case 708796262916273311 => (if rest == "ual" then "⊇" else "")
    case _ => ""
  }

  function LongLargeT(code: uint64, rest: string): string {
    match code
    case 721436376570939256 => (if rest == "qual" then "≅" else "")
    case _ => ""
  }

  function LongLargeU(code: uint64, rest: string): string {
    match code
    case 738279533145388385 => (if rest == "et" then "⎵" else "") case 738279533361746642 => (if rest == "thesis" then "⏝" else "")
    case 738867253862730596 => (if rest == "nArrow" then "⇅" else "") case 738878888181523965 => (if rest == "w" then "↕" else "")
    case 738882950141742228 => (if rest == "ium" then "⥮" else "") case 738776474678404401 => (if rest == "w" then "⇕" else "")
    case 738823112627893362 => (if rest == "rrow" then "↖" else "") case 738823112723414522 => (if rest == "Arrow" then "↗" else "")
    case _ => ""
  }

  function LongLargeV(code: uint64, rest: string): string {
    match code
    case 751736019531357505 => (if rest == "r" then "∣" else "") case 751736019531358143 => (if rest == "ne" then "|" else "")
    case 751736019531358580 => (if rest == "parator" then "❘" else "") case 751736019531358647 => (if rest == "lde" then "≀" else "")
    case 751736368949794846 => (if rest == "ace" then "\U{200A}" else "")
    case _ => ""
  }

  function LongLargeZ(code: uint64, rest: string): string {
    match code
    case 814271003334021915 => (if rest == "pace" then "\U{200B}" else "")
    case _ => ""
  }

  function LongSmallB(code: uint64, rest: string): string {
    match code
    case 31528294013434443 => (if rest == "n" then "϶" else "") case 33529871676574173 => (if rest == "edown" then "▽" else if rest == "eup" then "△" else "")
    case 34249635337755425 => (if rest == "ge" then "⧫" else "") case 34249635448506153 => (if rest == "e" then "▪" else "")
    case 34249635464461529 => (if rest == "gle" then "▴" else if rest == "gledown" then "▾" else if rest == "gleleft" then "◂" else if rest == "gleright" then "▸" else "")
    case _ => ""
  }

  function LongSmallC(code: uint64, rest: string): string {
    match code
    case 49205945703306750 => (if rest == "wleft" then "↺" else if rest == "wright" then "↻" else "") case 49205945703996792 => (if rest == "c" then "⊚" else "")
    case 49205945704000258 => (if rest == "h" then "⊝" else "") case 52184390683704746 => (if rest == "c" then "⋞" else "")
    case 52184390683716840 => (if rest == "c" then "⋟" else "") case 52184996007241946 => (if rest == "left" then "↶" else if rest == "right" then "↷" else "")
    case _ => ""
  }

  function LongSmallD(code: uint64, rest: string): string {
    match code
    case 64773425544157395 => (if rest == "t" then "♦" else "") case 64855882987723053 => (if rest == "mes" then "⋇" else "")
    case 66340448960363573 => (if rest == "edge" then "⌆" else "") case 66349069427007189 => (if rest == "rows" then "⇊" else "")
    case 66349073174970489 => (if rest == "nleft" then "⇃" else if rest == "nright" then "⇂" else "")
    case _ => ""
  }

  function LongSmallE(code: uint64, rest: string): string {
    match code
    case 82463311181014552 => (if rest == "s" then "⪕" else "") case 84188149111126194 => (if rest == "n" then "ℰ" else "")
    case 84188785029906439 => (if rest == "le" then "ⅇ" else "")
    case _ => ""
  }

  function LongSmallF(code: uint64, rest: string): string {
    match code
    case 94099067925324482 => (if rest == "seq" then "≒" else "")
    case _ => ""
  }

  function LongSmallH(code: uint64, rest: string): string {
    match code
    case 128852634416538267 => (if rest == "row" then "↩" else "") case 128852640434372968 => (if rest == "rrow" then "↪" else "")
    case _ => ""
  }

  function LongSmallL(code: uint64, rest: string): string {
    match code
    case 188871434418014354 => (if rest == "ail" then "↢" else "") case 188871441097273278 => (if rest == "ndown" then "↽" else if rest == "nup" then "↼" else "")
    case 188871445127045727 => (if rest == "rows" then "⇇" else "") case 188871451144880428 => (if rest == "rrow" then "↔" else if rest == "rrows" then "⇆" else "")
    case 188871451144880435 => (if rest == "arpoons" then "⇋" else "") case 188871451144880446 => (if rest == "quigarrow" then "↭" else "")
    case 188871453116738237 => (if rest == "imes" then "⋋" else "") case 191383701969305556 => (if rest == "row" then "⟵" else "")
    case 191383701969306618 => (if rest == "ghtarrow" then "⟷" else "") case 191383707987140257 => (if rest == "rrow" then "⟶" else "")
    case 191388192952433223 => (if rest == "eft" then "↫" else "") case 191388192952433229 => (if rest == "ight" then "↬" else "")
    case _ => ""
  }

  function LongSmallM(code: uint64, rest: string): string {
    match code
    case 204485510993605331 => (if rest == "gle" then "∡" else "")
    case _ => ""
  }

  function LongSmallN(code: uint64, rest: string): string {
    match code
    case 228323408024891297 => (if rest == "arrow" then "⇎" else "") case 229828149272866614 => (if rest == "w" then "⇏" else "")
    case 221871357737935751 => (if rest == "arrow" then "↮" else "") case 223376098985911068 => (if rest == "w" then "↛" else "")
    case 223620825901605742 => (if rest == "llel" then "∦" else "") case 223907979379105110 => (if rest == "eft" then "⋪" else if rest == "efteq" then "⋬" else "")
    case 223907979379105116 => (if rest == "ight" then "⋫" else if rest == "ighteq" then "⋭" else "")
    case _ => ""
  }

  function LongSmallP(code: uint64, rest: string): string {
    match code
    case 254627716340850872 => (if rest == "q" then "≼" else "") case 254627726942108976 => (if rest == "x" then "⪹" else "")
    case _ => ""
  }

  function LongSmallQ(code: uint64, rest: string): string {
    match code
    case 270991306752089630 => (if rest == "s" then "ℍ" else "")
    case _ => ""
  }

  function LongSmallR(code: uint64, rest: string): string {
    match code
    case 283670149767325421 => (if rest == "tail" then "↣" else "") case 283670149873345404 => (if rest == "ondown" then "⇁" else if rest == "onup" then "⇀" else "")
    case 283670149937310046 => (if rest == "rrows" then "⇄" else "") case 283670149937310053 => (if rest == "arpoons" then "⇌" else "")
    case 283670150032831232 => (if rest == "arrows" then "⇉" else "") case 283670150050640185 => (if rest == "arrow" then "↝" else "")
    case 283670150064130562 => (if rest == "times" then "⋌" else "") case 283717474194883888 => (if rest == "eq" then "≓" else "")
    case _ => ""
  }

  function LongSmallS(code: uint64, rest: string): string {
    match code
    case 299087945456089872 => (if rest == "lel" then "∥" else "") case 300273195596241303 => (if rest == "nus" then "∖" else "")
    case 302076557804859973 => (if rest == "silon" then "ϵ" else "") case 302076557804860658 => (if rest == "i" then "ϕ" else "")
    case 302265748190936570 => (if rest == "q" then "≽" else "") case 302265758792194674 => (if rest == "x" then "⪺" else "")
    case _ => ""
  }

  function LongSmallT(code: uint64, rest: string): string {
    match code
    case 314697178712096097 => (if rest == "x" then "≈" else "") case 317178614538549555 => (if rest == "wn" then "▿" else "")
    case 317178614538550049 => (if rest == "ft" then "◃" else if rest == "fteq" then "⊴" else "")
    case 317178614538550431 => (if rest == "ght" then "▹" else if rest == "ghteq" then "⊵" else "") case 318443455959818433 => (if rest == "tarrow" then "↞" else "")
    case 318443455959842500 => (if rest == "htarrow" then "↠" else "")
    case _ => ""
  }

  function LongSmallU(code: uint64, rest: string): string {
    match code
    case 332297306600205003 => (if rest == "w" then "↕" else "") case 332312182266542448 => (if rest == "eft" then "↿" else "")
    case 332312182266542454 => (if rest == "ight" then "↾" else "")
    case _ => ""
  }

  function LongSmallV(code: uint64, rest: string): string {
    match code
    case 344264177706543941 => (if rest == "eq" then "⊊\U{FE00}" else if rest == "eqq" then "⫋\U{FE00}" else "")
    case 344264177927085395 => (if rest == "eq" then "⊋\U{FE00}" else if rest == "eqq" then "⫌\U{FE00}" else "")
    case 344264237358541302 => (if rest == "eleft" then "⊲" else if rest == "eright" then "⊳" else "")
    case _ => ""
  }
}
