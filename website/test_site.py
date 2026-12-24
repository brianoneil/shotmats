"""Build in isolation, then check routes, translations and HTML structure."""
import json
import os
import re
from xml.etree import ElementTree as ET
import shutil
import tempfile
from zipfile import ZipFile
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

from build import build, OUT


class Page(HTMLParser):
    void = {"meta", "link", "img", "br", "hr", "input", "track"}

    def __init__(self, path):
        super().__init__()
        self.stack = []
        self.links = []
        self.ids = set()
        self.headings = 0
        self.feed(path.read_text())
        self.close()
        assert not self.stack and self.headings == 1, path

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag not in self.void:
            self.stack.append(tag)
        if tag == "img":
            assert "alt" in attrs
        if tag == "h1":
            self.headings += 1
        if "id" in attrs:
            assert attrs["id"] not in self.ids
            self.ids.add(attrs["id"])
        for key in ("href", "src"):
            if key in attrs:
                self.links.append(attrs[key])

    def handle_endtag(self, tag):
        if tag not in self.void:
            assert self.stack.pop() == tag, tag


def check_search():
    expected = set()
    titles, descriptions = set(), set()
    for path in OUT.rglob("*.html"):
        html = path.read_text()
        links = re.findall(r'<link rel="canonical" href="([^"]+)"', html)
        if path.stem == "404":
            assert not links
            continue
        route = path.relative_to(OUT).with_suffix("").as_posix()
        if path.stem == "index":
            route = route.removesuffix("index")
        url = "https://shotmats.com/" + route
        assert links == [url], path
        assert "noindex" not in html.lower()
        expected.add(url)
        title, = re.findall(r"<title>([^<]+)</title>", html)
        description, = re.findall(r'name="description"\s+content="([^"]+)"', html)
        assert title.strip() and description.strip()
        if path.parent == OUT:
            assert title not in titles and description not in descriptions
            titles.add(title)
            descriptions.add(description)
        if path.stem == "index":
            raw, = re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S)
            data = json.loads(raw)
            assert data["@context"] == "https://schema.org"
            nodes = {node["@type"]: node for node in data["@graph"]}
            org, app, site = nodes["Organization"], nodes["SoftwareApplication"], nodes["WebSite"]
            assert app["url"] == url and site["url"] == "https://shotmats.com/"
            assert app["publisher"] == site["publisher"] == {"@id": org["@id"]}
            assert (OUT / urlsplit(app["image"]).path.lstrip("/")).is_file()
    root = ET.parse(OUT / "sitemap.xml").getroot()
    ns = "{http://www.sitemaps.org/schemas/sitemap/0.9}"
    assert root.tag == ns + "urlset"
    urls = [entry.findtext(ns + "loc") for entry in root]
    assert sorted(urls) == sorted(expected)
    robots = (OUT / "robots.txt").read_text()
    assert "Sitemap: https://shotmats.com/sitemap.xml" in robots.splitlines()
    assert "Disallow: /" not in robots


def check():
    build()
    check_search()
    pages = {path: Page(path) for path in OUT.rglob("*.html")}
    with ZipFile(OUT / "press-kit.zip") as kit:
        assert kit.testzip() is None
        assert set(kit.namelist()) == {Path(url).name for url in pages[OUT / "press.html"].links
                                      if url.startswith("/assets/") and url.endswith((".jpg", ".webp"))}
    for path, page in pages.items():
        assert {"destinations", "download-dialog", "email"} <= page.ids
        assert sum(urlsplit(link).path == "/site.js" for link in page.links) == 1
        assert page.links.count("/analytics.js") == 1
        assert "/terms" in page.links
        for link in page.links:
            url = urlsplit(link)
            if url.scheme:
                continue
            target = OUT / url.path.lstrip("/") if url.path else path
            if target.is_dir():
                target = target / "index.html"
            if not target.suffix:
                target = target.with_suffix(".html")
            assert target.is_file(), (path, link)
            if url.fragment:
                assert url.fragment in pages[target].ids, link

    sample = json.loads(Path("locales/en.json").read_text())
    sample["common"]["terms"] = "Test & <sample>"
    file = Path("locales/ar.json")
    file.write_text(json.dumps(sample))
    build()
    check_search()
    result = (OUT / "ar/terms.html").read_text()
    assert 'lang="ar" dir="rtl"' in result
    assert 'href="/ar/terms">Test &amp; &lt;sample&gt;' in result
    assert 'href="/ar/privacy"' in result and 'hreflang="en"' in result
    assert 'href="/styles.css?v=' in result
    del sample["common"]["terms"]
    file.write_text(json.dumps(sample))
    try:
        build()
    except ValueError as error:
        assert "keys differ" in str(error)
    else:
        raise AssertionError("Missing translation accepted")


if __name__ == "__main__":
    source = Path(__file__).resolve().parent
    with tempfile.TemporaryDirectory() as tmp:
        for folder in ("public", "templates", "locales"):
            shutil.copytree(source / folder, Path(tmp) / folder)
        os.chdir(tmp)
        try:
            check()
        finally:
            os.chdir(source)
    print("Site checks passed")
