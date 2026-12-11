# -*- coding: utf-8 -*-
"""site/index.html puhta JavaScripti funktsioonide testid (käivitatakse Node'iga).

Veebivaate loogika (URL-i normaliseerimine, CSV parsija ja master.txt hierarhia
parsija) on kirjutatud inline-JS-ina failis site/index.html. Testid ekstraktida
need funktsioonid ja kontrollivad neid Node'i abil.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SITE = os.path.join(ROOT, "site", "index.html")


def _extract_js() -> str:
    with open(SITE, encoding="utf-8") as fh:
        html = fh.read()
    m = re.search(r"<script>\n(.*)\n</script>", html, re.S)
    assert m, "site/index.html ei sisalda <script> plokki"
    return m.group(1)


def _extract_function(js: str, name: str) -> str:
    """Leiab `function name(...) { ... }` ja tagastab selle (sulgude tasakaaluga)."""
    start = js.index("function %s(" % name)
    i = js.index("{", start)
    depth = 0
    for j in range(i, len(js)):
        if js[j] == "{":
            depth += 1
        elif js[j] == "}":
            depth -= 1
            if depth == 0:
                return js[start:j + 1]
    raise AssertionError("Funktsiooni %s lõppu ei leitud" % name)


@unittest.skipUnless(shutil.which("node"), "node ei ole PATH-is")
class SiteJsTest(unittest.TestCase):
    FUNCS = ["normUrl", "parseCSV", "parseHierarchy"]

    @classmethod
    def setUpClass(cls):
        js = _extract_js()
        cls.func_src = "\n".join(_extract_function(js, f) for f in cls.FUNCS)

    def _run_node(self, assertions: str) -> str:
        script = (
            self.func_src +
            "\n\nfunction eq(a, b, msg) { if (a !== b) { console.error('FAIL ' + msg + ': ' + JSON.stringify(a) + ' != ' + JSON.stringify(b)); process.exit(1); } }\n" +
            assertions +
            "\nconsole.log('JS OK');\n"
        )
        proc = subprocess.run(["node", "-e", script], capture_output=True, text=True, timeout=30)
        if proc.returncode != 0:
            self.fail("Node tõrge:\n" + (proc.stderr or proc.stdout))
        return proc.stdout

    def test_norm_url_www_case_trailing(self):
        self._run_node('eq(normUrl("https://www.NAIDE.ee/kontakt/"), "https://naide.ee/kontakt", "www+case+trailing");')

    def test_norm_url_strips_query(self):
        self._run_node('eq(normUrl("https://naide.ee/kontakt?otsing=x"), "https://naide.ee/kontakt", "query");')

    def test_norm_url_removes_default_port(self):
        self._run_node('eq(normUrl("http://naide.ee:80/"), "http://naide.ee", "port");')

    def test_parse_csv_plain(self):
        self._run_node(
            'eq(JSON.stringify(parseCSV("a,b,c\\n1,2,3\\n")), JSON.stringify([["a","b","c"],["1","2","3"]]), "csv plain");')

    def test_parse_csv_quoted_comma(self):
        self._run_node(
            'eq(JSON.stringify(parseCSV(\'a,"b,c",d\\n\')), JSON.stringify([["a","b,c","d"]]), "csv quoted");')

    def test_parse_hierarchy_paths_and_order(self):
        text = (
            "# ===== Eesti avalik veeb =====\n"
            "\n"
            "# Riik - Ministeeriumid\n"
            "https://www.sm.ee/kontakt # Siseministeerium\n"
            "# Maakonnad - Tartumaa - Linnad - Tartu - Kohtud\n"
            "https://www.kohus.ee/tartu-maakohus # Tartu Maakohus\n"
        )
        self._run_node(
            'var h = parseHierarchy(%s, false);'
            'eq(h.nameMap["Siseministeerium"].path[0], "Riik", "path0");'
            'eq(h.nameMap["Siseministeerium"].path[1], "Ministeeriumid", "path1");'
            'eq(h.nameMap["Tartu Maakohus"].path.join("|"), "Maakonnad|Tartumaa|Linnad|Tartu|Kohtud", "maakond path");'
            'eq(h.map[normUrl("https://www.sm.ee/kontakt")].order, 0, "order 0");' % json.dumps(text))


if __name__ == "__main__":
    unittest.main()
