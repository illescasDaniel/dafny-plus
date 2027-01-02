// What Go says about all characters and about 200,000 texts made at random, for Plus.Unicode to be compared with.
//
//	unicode-live lines   a line for each, which the Dafny program next to it reads
//	unicode-live sums    the numbers in packages/plus-unicode/tests/UnicodeSums.dfy
package main

import (
	"bufio"
	"fmt"
	"os"
	"strings"
	"unicode"
	"unicode/utf8"

	"golang.org/x/text/cases"
	"golang.org/x/text/unicode/norm"
)

var folder = cases.Fold()

// cases.Fold, but for the 86 capital letters of Cherokee: there it gives the small ones, and for the small ones the capital ones, so the two are never
// equal. CaseFolding.txt leaves the capital ones as they are.
func fold(s string) string {
	var b strings.Builder
	for _, r := range s {
		if 0x13A0 <= r && r <= 0x13F5 {
			b.WriteRune(r)
		} else {
			b.WriteString(folder.String(string(r)))
		}
	}
	return b.String()
}

// The same numbers as in UnicodeSums.dfy.
type dice struct{ seed uint64 }

func (d *dice) next(below uint64) uint64 {
	d.seed = (d.seed*1103515245 + 12345) % 2147483648
	return d.seed / 256 % below
}

// Where characters are that do something: marks, Hangul, scripts whose letters come together, and all.
var places = [][2]uint64{
	{0x41, 0x5B}, {0x61, 0x7B}, {0xC0, 0x250}, {0x300, 0x350}, {0x300, 0x350}, {0x300, 0x330}, {0x370, 0x460}, {0x591, 0x5EB}, {0x610, 0x660}, {0x900, 0xE50},
	{0x1100, 0x1113}, {0x1161, 0x1176}, {0x11A7, 0x11C3}, {0xAC00, 0xD7A4}, {0x1DC0, 0x1E00}, {0x1E00, 0x2000}, {0x20D0, 0x2130}, {0x3040, 0x3100}, {0x3099, 0x309B},
	{0xFB00, 0xFB50}, {0x11100, 0x11400}, {0x1D150, 0x1D1F0}, {0x0, 0xD800}, {0xE000, 0x110000},
}

func (d *dice) text() string {
	var b strings.Builder
	for n := d.next(12) + 1; n > 0; n-- {
		place := places[d.next(uint64(len(places)))]
		b.WriteRune(rune(place[0] + d.next(place[1]-place[0])))
	}
	return b.String()
}

// Each character in small letters, or in capital letters, as the dice say.
func (d *dice) other(s string) string {
	var b strings.Builder
	for _, r := range s {
		switch d.next(3) {
		case 0:
			r = unicode.ToLower(r)
		case 1:
			r = unicode.ToUpper(r)
		}
		b.WriteRune(r)
	}
	return b.String()
}

// Half of its characters in small letters: for UnicodeSums.dfy, as Plus.Unicode has no function for capital letters.
func (d *dice) lower(s string) string {
	var b strings.Builder
	for _, r := range s {
		if d.next(2) == 0 {
			r = unicode.ToLower(r)
		}
		b.WriteRune(r)
	}
	return b.String()
}

func flags(r rune) int {
	n := 0
	for i, is := range []bool{unicode.IsSpace(r), unicode.IsControl(r), unicode.Is(unicode.Mn, r), unicode.IsPunct(r), unicode.IsLetter(r), unicode.IsUpper(r), unicode.IsLower(r), unicode.IsDigit(r)} {
		if is {
			n |= 1 << i
		}
	}
	return n
}

// The smallest character that differs from r only in being a capital or small letter.
func smallest(r rune) rune {
	least := r
	for x := unicode.SimpleFold(r); x != r; x = unicode.SimpleFold(x) {
		least = min(least, x)
	}
	return least
}

func class(r rune) uint8 { return norm.NFD.PropertiesString(string(r)).CCC() }

func scalars(do func(rune)) {
	for r := rune(0); r < 0x110000; r++ {
		if utf8.ValidRune(r) {
			do(r)
		}
	}
}

const texts = 200000

func hex(s string) string {
	var b strings.Builder
	for i, r := range []rune(s) {
		if i > 0 {
			b.WriteByte(' ')
		}
		fmt.Fprintf(&b, "%X", r)
	}
	return b.String()
}

func lines(out *bufio.Writer) {
	all := func(s string) string {
		return strings.Join([]string{hex(s), hex(norm.NFD.String(s)), hex(norm.NFC.String(s)), hex(fold(s)), hex(strings.ToLower(s))}, ";")
	}
	scalars(func(r rune) { fmt.Fprintf(out, "%s;%X;%X;%X\n", all(string(r)), flags(r), class(r), smallest(r)) })
	d := &dice{1}
	for range texts {
		s := d.text()
		other := d.other(s)
		fmt.Fprintf(out, "%s;%s;%t\n", all(s), hex(other), strings.EqualFold(s, other))
	}
}

// A sum of texts, in which the order counts.
type sum struct{ n uint64 }

func (s *sum) add(x uint64) { s.n = (s.n*65537 + x + 1) % 4294967291 }
func (s *sum) text(t string) {
	for _, r := range t {
		s.add(uint64(r))
	}
	s.add(0x110000)
}

func sums(out *bufio.Writer) {
	var nfd, nfc, folded, lower, kinds, same sum
	show := func(name string) {
		fmt.Fprintf(out, "  const %s: Sums := Sums(nfd := %d, nfc := %d, fold := %d, lower := %d, kinds := %d, same := %d)\n", name, nfd.n, nfc.n, folded.n, lower.n, kinds.n, same.n)
		nfd, nfc, folded, lower, kinds, same = sum{}, sum{}, sum{}, sum{}, sum{}, sum{}
	}
	add := func(s string) {
		nfd.text(norm.NFD.String(s))
		nfc.text(norm.NFC.String(s))
		folded.text(fold(s))
		lower.text(strings.ToLower(s))
	}
	scalars(func(r rune) {
		add(string(r))
		kinds.add(uint64(flags(r)))
		kinds.add(uint64(class(r)))
		same.add(uint64(smallest(r)))
	})
	show("OfCharacters")
	d := &dice{1}
	for range texts {
		s := d.text()
		add(s)
		kinds.add(uint64(len([]rune(s))))
		if strings.EqualFold(s, d.lower(s)) {
			same.add(1)
		} else {
			same.add(0)
		}
	}
	show("OfTexts")
}

func main() {
	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()
	if len(os.Args) == 2 && os.Args[1] == "sums" {
		sums(out)
	} else {
		lines(out)
	}
}
