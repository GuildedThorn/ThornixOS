"""Read-only voice lookups against Granite's offline library."""

import asyncio
from html import unescape
from html.parser import HTMLParser
import json
import re
from urllib.parse import quote


WIKI = "http://172.16.25.4:8082"
REFERENCE = "http://172.16.25.4:8083"
BOOK = "wikipedia_en_all_maxi_2026-08"


def request(text):
    """Recognize explicit lookups, leaving commands and ordinary chat alone."""
    text = " ".join(text.casefold().split()).strip(" .?!")
    text = re.sub(r"^(?:casita,? |please |can you |could you )+", "", text)
    match = re.fullmatch(
        r"(?:(?:read|look up|explain|summarize|what is|tell me about) )?"
        r"r\.? ?f\.? ?c\.? ?(\d(?: *\d){0,4})", text
    )
    if match:
        return "RFC", match[1].replace(" ", "")
    if text in ("show me the map", "open maps", "show me the offline map"):
        return "Map", "illinois"
    match = re.fullmatch(
        r"(?:show (?:me )?(?:an? |the )?(?:offline )?map of |map )(.+)"
        r"|(?:show (?:me )?|find |locate |where is )(.+) on (?:the |my )?(?:offline )?map",
        text,
    )
    if match:
        return "Map", (match[1] or match[2])[:100]
    match = re.fullmatch(
        r"(?:(?:search|check|ask|read|look up on) )?(?:(?:the|my) )?"
        r"(?:offline )?(?:wikipedia article|wiki(?:pedia)?) (?:for |about |on )?(.+)"
        r"|(?:look up|find|search for|tell me about|read about) (.+?) "
        r"(?:on|in) (?:(?:the|my) )?(?:offline )?wiki(?:pedia)?", text
    )
    if match:
        return "Wikipedia", (match[1] or match[2])[:100]
    return None


class Article(HTMLParser):
    """Extract lead prose and geographic metadata, skipping infoboxes and notes."""

    def __init__(self):
        super().__init__()
        self.coordinates = None
        self.paragraph = None
        self.lead = ""
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in ("table", "script", "style", "sup", "figure"):
            self.skip += 1
        if tag == "meta" and dict(attrs).get("name") == "geo.position":
            value = dict(attrs).get("content") or ""
            if re.fullmatch(r"[\d.]+;\s*-[\d.]+", value):
                lat, lon = map(float, value.split(";"))
                if 36.8 <= lat <= 42.7 and -91.7 <= lon <= -87.3:
                    self.coordinates = [lat, lon]
        if tag == "p" and not self.skip and not self.lead:
            self.paragraph = []

    def handle_data(self, data):
        if self.paragraph is not None and not self.skip:
            self.paragraph.append(data)

    def handle_endtag(self, tag):
        if tag in ("table", "script", "style", "sup", "figure"):
            self.skip = max(0, self.skip - 1)
        if tag == "p" and self.paragraph is not None:
            prose = " ".join("".join(self.paragraph).split())
            if len(prose) >= 30:
                self.lead = prose
            self.paragraph = None


def spoken(text):
    sentences = re.split(r"(?<=[.!?])\s+(?=[A-Z])", " ".join(text.split()))
    answer = " ".join(sentences[:2])
    if len(answer) > 360:
        answer = sentences[0]
    return answer if len(answer) <= 360 else answer[:356].rsplit(" ", 1)[0] + "…"


async def _read(session, url, **params):
    async with session.get(url, params=params, allow_redirects=False) as response:
        if response.status != 200:
            raise ValueError("Offline document unavailable")
        data = bytearray()
        async for chunk in response.content.iter_chunked(16384):
            data.extend(chunk)
            if len(data) >= 262144:
                break
        return data.decode("utf-8", errors="replace")


async def lookup(session, kind, topic):
    """Return speech and optional map center. Never follow arbitrary article links."""
    async with asyncio.timeout(10):
        if kind == "RFC":
            body = await _read(session, f"{REFERENCE}/rfc/rfc{int(topic)}.txt")
            abstract = re.search(r"(?im)^abstract\s*\n(.*?)(?:\n\s*\n)", body, re.S)
            if not abstract:
                return f"I couldn't find an abstract for RFC {topic}.", None
            prose = re.sub(r"-\n\s+", "-", abstract[1])
            return f"RFC {topic}. {spoken(prose)}", None
        if kind == "Map" and topic == "illinois":
            return "Here's the offline Illinois map.", [40, -89]

        terms = [topic]
        if kind == "Map":
            topic = re.sub(r",? illinois$", "", topic)
            terms = [f"{topic}, illinois", topic]
        for term in terms:
            results = json.loads(await _read(session, f"{WIKI}/suggest", content=BOOK, term=term))
            if not isinstance(results, list):
                raise ValueError("Invalid suggestions")
            for item in results:
                if not isinstance(item, dict) or item.get("kind") != "path":
                    continue
                title = unescape(str(item.get("value", "")))
                if title.casefold() != term:
                    continue
                path = unescape(str(item.get("path", "")))
                if path in ("", ".", "..") or "/" in path:
                    continue
                html = await _read(session, f"{WIKI}/content/{BOOK}/{quote(path, safe='')}")
                article = Article()
                await asyncio.to_thread(article.feed, html)
                if kind == "Map":
                    if article.coordinates:
                        return f"Here's {title} on the offline map.", article.coordinates
                    break
                if article.lead:
                    return "From offline Wikipedia: " + spoken(article.lead), None
        if kind == "Map":
            return "I couldn't locate that place on the offline Illinois map.", None
        return "I couldn't find an exact article. Try the full Wikipedia title.", None
