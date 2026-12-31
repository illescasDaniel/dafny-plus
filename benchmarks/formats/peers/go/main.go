// The jobs of ../../src/Main.dfy that the standard library of Go can do.
package main

import (
	"encoding/xml"
	"fmt"
	"io"
	"os"
	"regexp"
	"strings"
	"time"
)

// An element with everything in it, as Plus.Xml has it.
type node struct {
	name       string
	attributes []xml.Attr
	text       string
	children   []*node
}

func read(text string) *node {
	top := &node{}
	open := []*node{top}
	reader := xml.NewDecoder(strings.NewReader(text))
	for {
		token, err := reader.Token()
		if err == io.EOF {
			return top
		} else if err != nil {
			panic(err)
		}
		in := open[len(open)-1]
		switch t := token.(type) {
		case xml.StartElement:
			child := &node{name: t.Name.Local, attributes: t.Attr}
			in.children = append(in.children, child)
			open = append(open, child)
		case xml.EndElement:
			open = open[:len(open)-1]
		case xml.CharData:
			in.children = append(in.children, &node{text: string(t)})
		}
	}
}

func main() {
	bytes, err := os.ReadFile(os.Args[2])
	if err != nil {
		panic(err)
	}
	text := string(bytes)
	var work func() int
	switch os.Args[1] {
	case "xml":
		work = func() int { read(text); return 1 }
	case "regex":
		re := regexp.MustCompile(os.Args[3])
		work = func() int { return len(re.FindAllStringIndex(text, -1)) }
	default:
		fmt.Println("no such job")
		os.Exit(1)
	}
	fastest, got := time.Hour, 0
	for i := 0; i < 7; i++ {
		start := time.Now()
		got = work()
		if took := time.Since(start); took < fastest {
			fastest = took
		}
	}
	fmt.Println(fastest.Microseconds(), got)
}
