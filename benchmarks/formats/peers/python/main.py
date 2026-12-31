"""The jobs of ../../src/Main.dfy with what Python brings, and PyYAML with its parser in C."""
import re, sys, time, tomllib
import xml.etree.ElementTree as xml

job, path, *pattern = sys.argv[1:]
text = open(path, encoding="utf-8").read()
if job == "toml": work = lambda: tomllib.loads(text) and 1
elif job == "yaml":
    import yaml
    work = lambda: yaml.load(text, Loader=yaml.CSafeLoader) and 1
elif job == "xml": work = lambda: len(xml.fromstring(text)) and 1
elif job == "write-xml": tree = xml.fromstring(text); work = lambda: len(xml.tostring(tree, encoding="unicode"))
elif job == "html":
    import lxml.html
    work = lambda: len(lxml.html.document_fromstring(text)) and 1
elif job == "html-find":
    import lxml.html, lxml.cssselect
    page, find = lxml.html.document_fromstring(text), lxml.cssselect.CSSSelector('article.new table.prices tr > td:last-child, nav a[href^="/"]')
    work = lambda: len(find(page))
elif job == "html-clean":
    import nh3
    work = lambda: len(nh3.clean(text))
elif job == "regex": expression = re.compile(pattern[0], re.ASCII); work = lambda: sum(1 for _ in expression.finditer(text))
else: sys.exit("no such job")
fastest = None
for _ in range(7):
    start = time.perf_counter_ns(); got = work(); took = time.perf_counter_ns() - start
    fastest = took if fastest is None else min(fastest, took)
print(fastest // 1000, got)
