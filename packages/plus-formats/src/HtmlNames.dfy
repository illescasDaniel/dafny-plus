// The names that HtmlTree knows, as numbers: so that it is one step to see which one a tag has.
module Plus.HtmlNames {
  import opened Std.BoundedInts
  import opened Buffers
  import Plain = Text

  // The letters and digits of a name with base 37. 0: another name, as those of a page's own elements, or one with more than 12 letters.
  type Tag = uint64

  function Digit(c: char): (r: uint64)
    ensures r < 37
  { if 'a' <= c <= 'z' then c as uint64 - 96 else if '0' <= c <= '9' then c as uint64 - 21 else 0 }

  function TagOf(name: string): Tag { if |name| > 12 then 0 else From(name, 0, 0) }
  by method {
    var n := Size(name);
    if n > 12 { return 0; }
    return From(name, 0, 0);
  }

  const Limits: seq<nat> := [1, 37, 1369, 50653, 1874161, 69343957, 2565726409, 94931877133, 3512479453921, 129961739795077, 4808584372417849, 177917621779460413, 6582952005840035281]

  function From(name: string, i: uint32, code: uint64): Tag
    requires i as int <= |name| <= 12 && code as int < Limits[i]
    decreases |name| - i as int
  { if i == |name| as uint32 then code else var digit := Digit(name[i]); if digit == 0 then 0 else From(name, i + 1, code * 37 + digit) }

  const A: Tag := 1   const Abbr: Tag := 53483   const Address: Tag := 2851518202   const Applet: Tag := 100157614   const Area: Tag := 75481
  const Article: Tag := 3851861288   const Aside: Tag := 2849042   const Audio: Tag := 2943698   const B: Tag := 2   const Base: Tag := 103383
  const Basefont: Tag := 193756711654   const Bdi: Tag := 2895   const Bdo: Tag := 2901   const Bgsound: Tag := 5653258642   const Big: Tag := 3078
  const Blockquote: Tag := 303505704102685   const Body: Tag := 122014   const Br: Tag := 92   const Button: Tag := 179086304   const Caption: Tag := 7797535710
  const Center: Tag := 218139401   const Cite: Tag := 165025   const Code: Tag := 172647   const Col: Tag := 4674   const Colgroup: Tag := 324127707227
  const Data: Tag := 204722   const Datalist: Tag := 383682609122   const Dd: Tag := 152   const Del: Tag := 5673   const Details: Tag := 10647172078
  const Dfn: Tag := 5712   const Dialog: Tag := 294310920   const Dir: Tag := 5827   const Div: Tag := 5831   const Dl: Tag := 160   const Dt: Tag := 168
  const Em: Tag := 198   const Embed: Tag := 10032221   const Fieldset: Tag := 593052239024   const Figcaption: Tag := 812055074531392   const Figure: Tag := 433315182
  const Font: Tag := 324991   const Footer: Tag := 444963535   const Form: Tag := 325132   const Frame: Tag := 12158575   const Frameset: Tag := 615868325691
  const H1: Tag := 324   const H2: Tag := 325   const H3: Tag := 326   const H4: Tag := 327   const H5: Tag := 328   const H6: Tag := 329   const Head: Tag := 412110
  const Header: Tag := 564178793   const Hgroup: Tag := 568803865   const Hr: Tag := 314   const Html: Tag := 433097   const I: Tag := 9   const Iframe: Tag := 636254188
  const Image: Tag := 17527571   const Img: Tag := 12809   const Input: Tag := 17599292   const Ins: Tag := 12858   const Kbd: Tag := 15137
  const Keygen: Tag := 773430439   const Legend: Tag := 841860227   const Li: Tag := 453   const Link: Tag := 620686   const Listing: Tag := 31449447486
  const Main: Tag := 660205   const Map: Tag := 17850   const Mark: Tag := 660535   const Marquee: Tag := 33458412212   const Math: Tag := 660606
  const Menu: Tag := 665873   const Meta: Tag := 666075   const Nav: Tag := 19225   const Nobr: Tag := 729769   const Noembed: Tag := 36970361302
  const Noframes: Tag := 1367982043291   const Noscript: Tag := 1368856258350   const Object: Tag := 1044421183   const Ol: Tag := 567
  const Optgroup: Tag := 1466430710888   const OptionTag: Tag := 1071171881   const P: Tag := 16   const Param: Tag := 30061921   const Plaintext: Tag := 57342070869421
  const Pre: Tag := 22575   const Q: Tag := 17   const Rb: Tag := 668   const Rp: Tag := 682   const Rt: Tag := 686   const Rtc: Tag := 25385   const Ruby: Tag := 940602
  const S: Tag := 19   const Samp: Tag := 964273   const Script: Tag := 1324082353   const Search: Tag := 1326981402   const Section: Tag := 49102169989
  const Select: Tag := 1327520800   const Small: Tag := 36269373   const SourceTag: Tag := 1346736069   const Span: Tag := 984362   const Strike: Tag := 1355942890
  const Strong: Tag := 1355951217   const Style: Tag := 36656793   const Sub: Tag := 26790   const Summary: Tag := 50230049510   const Sup: Tag := 26804
  const Svg: Tag := 26832   const Table: Tag := 37537060   const Tbody: Tag := 37605234   const Td: Tag := 744   const Template: Tag := 1912398242672
  const Textarea: Tag := 1913167988374   const Tfoot: Tag := 37808248   const Th: Tag := 748   const Thead: Tag := 37895330   const Time: Tag := 1025867
  const Title: Tag := 37966926   const Tr: Tag := 758   const Track: Tag := 38396465   const Tt: Tag := 760   const U: Tag := 21   const Ul: Tag := 789
  const Var: Tag := 30173   const Video: Tag := 41693095   const Canvas: Tag := 210645348   const Portal: Tag := 1138554910   const Fencedframe: Tag := 29550787559635220   const Webview: Tag := 59363302409
  const Permission: Tag := 2098693022902517   const Geolocation: Tag := 34363764377062856   const Usermedia: Tag := 75579875644307   const Model: Tag := 25129561
  const Wbr: Tag := 31579   const Xmp: Tag := 33353

  // SVG has capital letters in some names, and the tokens have none.
  function SvgNames(): map<string, string> {
    map[
    "altglyph" := "altGlyph", "altglyphdef" := "altGlyphDef", "altglyphitem" := "altGlyphItem", "animatecolor" := "animateColor", "animatemotion" := "animateMotion",
    "animatetransform" := "animateTransform", "clippath" := "clipPath", "feblend" := "feBlend", "fecolormatrix" := "feColorMatrix",
    "fecomponenttransfer" := "feComponentTransfer", "fecomposite" := "feComposite", "feconvolvematrix" := "feConvolveMatrix", "fediffuselighting" := "feDiffuseLighting",
    "fedisplacementmap" := "feDisplacementMap", "fedistantlight" := "feDistantLight", "feflood" := "feFlood", "fefunca" := "feFuncA", "fefuncb" := "feFuncB",
    "fefuncg" := "feFuncG", "fefuncr" := "feFuncR", "fegaussianblur" := "feGaussianBlur", "feimage" := "feImage", "femerge" := "feMerge", "femergenode" := "feMergeNode",
    "femorphology" := "feMorphology", "feoffset" := "feOffset", "fepointlight" := "fePointLight", "fespecularlighting" := "feSpecularLighting",
    "fespotlight" := "feSpotLight", "fetile" := "feTile", "feturbulence" := "feTurbulence", "foreignobject" := "foreignObject", "glyphref" := "glyphRef",
    "lineargradient" := "linearGradient", "radialgradient" := "radialGradient", "textpath" := "textPath"]
  }

  function SvgAttributes(): map<string, string> {
    map[
    "attributename" := "attributeName", "attributetype" := "attributeType", "basefrequency" := "baseFrequency", "baseprofile" := "baseProfile", "calcmode" := "calcMode",
    "clippathunits" := "clipPathUnits", "diffuseconstant" := "diffuseConstant", "edgemode" := "edgeMode", "filterunits" := "filterUnits", "glyphref" := "glyphRef",
    "gradienttransform" := "gradientTransform", "gradientunits" := "gradientUnits", "kernelmatrix" := "kernelMatrix", "kernelunitlength" := "kernelUnitLength",
    "keypoints" := "keyPoints", "keysplines" := "keySplines", "keytimes" := "keyTimes", "lengthadjust" := "lengthAdjust", "limitingconeangle" := "limitingConeAngle",
    "markerheight" := "markerHeight", "markerunits" := "markerUnits", "markerwidth" := "markerWidth", "maskcontentunits" := "maskContentUnits",
    "maskunits" := "maskUnits", "numoctaves" := "numOctaves", "pathlength" := "pathLength", "patterncontentunits" := "patternContentUnits",
    "patterntransform" := "patternTransform", "patternunits" := "patternUnits", "pointsatx" := "pointsAtX", "pointsaty" := "pointsAtY", "pointsatz" := "pointsAtZ",
    "preservealpha" := "preserveAlpha", "preserveaspectratio" := "preserveAspectRatio", "primitiveunits" := "primitiveUnits", "refx" := "refX", "refy" := "refY",
    "repeatcount" := "repeatCount", "repeatdur" := "repeatDur", "requiredextensions" := "requiredExtensions", "requiredfeatures" := "requiredFeatures",
    "specularconstant" := "specularConstant", "specularexponent" := "specularExponent", "spreadmethod" := "spreadMethod", "startoffset" := "startOffset",
    "stddeviation" := "stdDeviation", "stitchtiles" := "stitchTiles", "surfacescale" := "surfaceScale", "systemlanguage" := "systemLanguage",
    "tablevalues" := "tableValues", "targetx" := "targetX", "targety" := "targetY", "textlength" := "textLength", "viewbox" := "viewBox", "viewtarget" := "viewTarget",
    "xchannelselector" := "xChannelSelector", "ychannelselector" := "yChannelSelector", "zoomandpan" := "zoomAndPan"]
  }

  // <!DOCTYPE>s of pages from before 2000, where a table may be in a paragraph.
  predicate IsOldPage(kind: string, public: string, system: string, hasPublic: bool, hasSystem: bool, isWrong: bool) {
    || isWrong || kind != "html" || Plain.ToLowerAscii(system) == "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd"
    || (hasPublic
        && var public := Plain.ToLowerAscii(public);
        || public in ["-//w3o//dtd w3 html strict 3.0//en//", "-/w3c/dtd html 4.0 transitional/en", "html"]
        || (!hasSystem && ("-//w3c//dtd html 4.01 frameset//" <= public || "-//w3c//dtd html 4.01 transitional//" <= public))
        || exists start <- OldPages() :: start <= public)
  }

  function OldPages(): seq<string> {
    [
      "+//silmaril//dtd html pro v0r11 19970101//", "-//advasoft ltd//dtd html 3.0 aswedit + extensions//", "-//as//dtd html 3.0 aswedit + extensions//",
      "-//ietf//dtd html 2.0 level 1//", "-//ietf//dtd html 2.0 level 2//", "-//ietf//dtd html 2.0 strict level 1//", "-//ietf//dtd html 2.0 strict level 2//",
      "-//ietf//dtd html 2.0 strict//", "-//ietf//dtd html 2.0//", "-//ietf//dtd html 2.1e//", "-//ietf//dtd html 3.0//", "-//ietf//dtd html 3.2 final//",
      "-//ietf//dtd html 3.2//", "-//ietf//dtd html 3//", "-//ietf//dtd html level 0//", "-//ietf//dtd html level 1//", "-//ietf//dtd html level 2//",
      "-//ietf//dtd html level 3//", "-//ietf//dtd html strict level 0//", "-//ietf//dtd html strict level 1//", "-//ietf//dtd html strict level 2//",
      "-//ietf//dtd html strict level 3//", "-//ietf//dtd html strict//", "-//ietf//dtd html//", "-//metrius//dtd metrius presentational//",
      "-//microsoft//dtd internet explorer 2.0 html strict//", "-//microsoft//dtd internet explorer 2.0 html//", "-//microsoft//dtd internet explorer 2.0 tables//",
      "-//microsoft//dtd internet explorer 3.0 html strict//", "-//microsoft//dtd internet explorer 3.0 html//", "-//microsoft//dtd internet explorer 3.0 tables//",
      "-//netscape comm. corp.//dtd html//", "-//netscape comm. corp.//dtd strict html//", "-//o'reilly and associates//dtd html 2.0//",
      "-//o'reilly and associates//dtd html extended 1.0//", "-//o'reilly and associates//dtd html extended relaxed 1.0//",
      "-//softquad software//dtd hotmetal pro 6.0::19990601::extensions to html 4.0//", "-//softquad//dtd hotmetal pro 4.0::19971010::extensions to html 4.0//",
      "-//spyglass//dtd html 2.0 extended//", "-//sq//dtd html 2.0 hotmetal + extensions//", "-//sun microsystems corp.//dtd hotjava html//",
      "-//sun microsystems corp.//dtd hotjava strict html//", "-//w3c//dtd html 3 1995-03-24//", "-//w3c//dtd html 3.2 draft//", "-//w3c//dtd html 3.2 final//",
      "-//w3c//dtd html 3.2//", "-//w3c//dtd html 3.2s draft//", "-//w3c//dtd html 4.0 frameset//", "-//w3c//dtd html 4.0 transitional//",
      "-//w3c//dtd html experimental 19960712//", "-//w3c//dtd html experimental 970421//", "-//w3c//dtd w3 html//", "-//w3o//dtd w3 html 3.0//",
      "-//webtechs//dtd mozilla html 2.0//", "-//webtechs//dtd mozilla html//"
    ]
  }
}
