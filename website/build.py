"""Render static pages for each complete locale. Run from the website directory."""
import hashlib
import json
import re
import shutil
from zipfile import ZipFile
from xml.etree import ElementTree as ET
from html import escape
from pathlib import Path

OUT = Path("build/site")
TOKEN = re.compile(r"{{([\w.]+)}}")
MARKUP = re.compile(r'<span class="accent">|</span>|<a href="[^"]+">|</a>')


ORIGIN = "https://shotmats.com"


def canonical(lang, page):
    prefix = "" if lang == "en" else "/" + lang
    return ORIGIN + prefix + ("/" if page == "index" else "/" + page)


def discovery(languages, pages):
    root = ET.Element("urlset", xmlns="http://www.sitemaps.org/schemas/sitemap/0.9")
    for lang in sorted(languages):
        for page in sorted(pages):
            if page != "404":
                ET.SubElement(ET.SubElement(root, "url"), "loc").text = canonical(lang, page)
    ET.indent(root)
    ET.ElementTree(root).write(OUT / "sitemap.xml", encoding="utf-8", xml_declaration=True)
    (OUT / "robots.txt").write_text(f"User-agent: *\nAllow: /\n\nSitemap: {ORIGIN}/sitemap.xml\n")


def structured_data(description, url):
    publisher = {"@id": ORIGIN + "/#publisher"}
    site = {"@id": ORIGIN + "/#website"}
    graph = [
        {**publisher, "@type": "Organization", "name": "Brainivy Labs"},
        {**site, "@type": "WebSite", "name": "ShotMats", "url": ORIGIN + "/", "publisher": publisher},
        {"@type": "SoftwareApplication", "@id": ORIGIN + "/#app", "name": "ShotMats",
         "url": url, "description": description, "publisher": publisher,
         "applicationCategory": "GraphicsApplication", "operatingSystem": ["iOS", "iPadOS", "macOS"],
         "image": ORIGIN + "/assets/icon.webp"},
    ]
    data = json.dumps({"@context": "https://schema.org", "@graph": graph}).replace("<", r"\u003c")
    return f'<script type="application/ld+json">{data}</script>'


def render(template, page, lang, catalog, languages):
    prefix = "" if lang == "en" else "/" + lang
    direction = "rtl" if lang.split("-")[0] in {"ar", "he", "fa", "ur"} else "ltr"
    values = {"lang": lang, "dir": direction, **catalog[page]}
    values.update({"common." + k: v for k, v in catalog["common"].items()})

    def substitute(match):
        value = values[match[1]]
        # Only restore inline tags already present in the English source.
        pieces = []
        offset = 0
        for tag in MARKUP.finditer(value):
            pieces.extend([escape(value[offset:tag.start()]), tag[0]])
            offset = tag.end()
        return "".join(pieces) + escape(value[offset:])

    result = TOKEN.sub(substitute, template)
    if "{{" in result or "}}" in result:
        raise ValueError(f"Unresolved token in {lang}/{page}")
    result = re.sub(r'href="/(?!assets/|press-kit\.zip|styles\.css)', f'href="{prefix}/', result)
    result = result.replace('property="og:url" content="https://shotmats.com/"',
                            f'property="og:url" content="https://shotmats.com{prefix}/"')
    if page != "404":
        url = canonical(lang, page)
        links = [f'<link rel="canonical" href="{url}" />']
        if len(languages) > 1:
            for code in sorted(languages):
                links.append(f'<link rel="alternate" hreflang="{code}" href="{canonical(code, page)}" />')
        if page == "index":
            links.append(structured_data(catalog[page]["description"], url))
        result = result.replace("</title>", "</title>\n    " + "\n    ".join(links))
    return result.replace("</head>", '<script defer src="/analytics.js"></script>\n  </head>')


def build():
    catalogs = {f.stem: json.loads(f.read_text()) for f in Path("locales").glob("*.json")}
    english = catalogs["en"]
    templates = {f.stem: f.read_text() for f in Path("templates").glob("*.html")}
    header = Path("templates/header.inc").read_text().rstrip()
    for name, source in templates.items():
        link = f'href="/{name}"'
        nav = header.replace(link, link + ' aria-current="page"')
        templates[name] = source.replace("    <!-- shared header -->", nav)
    if english.keys() != set(templates) | {"common"}:
        raise ValueError("Expected a catalog section for each template")
    if OUT.exists():
        shutil.rmtree(OUT)
    shutil.copytree("public", OUT)
    with ZipFile(OUT / "press-kit.zip", "w") as archive:
        for asset in re.findall(r'href="/assets/([^"]+)" download', templates["press"]):
            archive.write(OUT / "assets" / asset, asset)
    versions = {name: hashlib.sha256((OUT / name).read_bytes()).hexdigest()[:12]
                for name in ("styles.css", "site.js")}
    for lang, catalog in catalogs.items():
        if not re.fullmatch("[a-z]{2,3}(-[A-Za-z0-9]+)*", lang) or catalog.keys() != english.keys():
            raise ValueError(f"Invalid locale or missing page in {lang}")
        for section, strings in english.items():
            if strings.keys() != catalog[section].keys():
                raise ValueError(f"Translation keys differ in {lang}/{section}")
            for key, original in strings.items():
                value = catalog[section][key]
                if not value.strip() or MARKUP.findall(value) != MARKUP.findall(original):
                    raise ValueError(f"Missing text or changed links in {lang}/{section}/{key}")
        directory = OUT if lang == "en" else OUT / lang
        directory.mkdir(exist_ok=True)
        for page, template in templates.items():
            html = render(template, page, lang, catalog, catalogs)
            for name, version in versions.items():
                html = html.replace(f'"/{name}"', f'"/{name}?v={version}"')
            (directory / (page + ".html")).write_text(html)
    discovery(catalogs, templates)
    print(f"Built {len(templates)} pages for {', '.join(catalogs)}")


if __name__ == "__main__":
    build()
