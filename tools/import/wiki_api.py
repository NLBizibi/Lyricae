"""Client minimal pour l'API MediaWiki du wiki NOPLP.

Aucune dépendance externe : urllib + cache disque. Le client est volontairement
prudent (User-Agent explicite, throttling, backoff) pour rester un bon citoyen
de l'API Fandom.
"""

from __future__ import annotations

import hashlib
import json
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Iterable

API_URL = "https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php"
USER_AGENT = (
    "Lyricae/0.1 (projet personnel; "
    "https://github.com/NLBizibi/Lyricae)"
)
BATCH_SIZE = 50  # limite MediaWiki pour une requête `titles=`
RETRYABLE_HTTP = {429, 500, 502, 503, 504}


class WikiError(RuntimeError):
    """Erreur fatale ou épuisement des tentatives sur l'API."""


def _cache_key(title: str) -> str:
    return hashlib.sha1(title.encode("utf-8")).hexdigest()


class WikiClient:
    def __init__(
        self,
        cache_dir: Path,
        delay: float = 0.5,
        refresh: bool = False,
        timeout: int = 40,
    ) -> None:
        self.cache_dir = Path(cache_dir)
        self.pages_dir = self.cache_dir / "pages"
        self.pages_dir.mkdir(parents=True, exist_ok=True)
        self.delay = max(delay, 0.0)
        self.refresh = refresh
        self.timeout = timeout
        self._last_request = 0.0
        self.request_count = 0

    # ------------------------------------------------------------------ HTTP
    def _throttle(self) -> None:
        elapsed = time.monotonic() - self._last_request
        if elapsed < self.delay:
            time.sleep(self.delay - elapsed)
        self._last_request = time.monotonic()

    def _request(self, params: dict, retries: int = 5) -> dict:
        query = {"format": "json", "formatversion": 2, "maxlag": 5, **params}
        url = API_URL + "?" + urllib.parse.urlencode(query)
        last_error: Exception | None = None

        for attempt in range(retries):
            self._throttle()
            try:
                request = urllib.request.Request(
                    url,
                    headers={
                        "User-Agent": USER_AGENT,
                        "Accept": "application/json",
                    },
                )
                with urllib.request.urlopen(request, timeout=self.timeout) as response:
                    payload = json.loads(response.read().decode("utf-8"))
                self.request_count += 1

                if "error" in payload:
                    error = payload["error"]
                    if error.get("code") in {"maxlag", "ratelimited"} and attempt < retries - 1:
                        time.sleep(2 ** attempt)
                        continue
                    raise WikiError(f"API: {error.get('code')} — {error.get('info')}")
                return payload

            except urllib.error.HTTPError as exc:
                last_error = exc
                if exc.code in RETRYABLE_HTTP and attempt < retries - 1:
                    time.sleep(2 ** attempt)
                    continue
                raise WikiError(f"HTTP {exc.code} sur {url}") from exc
            except (urllib.error.URLError, TimeoutError) as exc:
                last_error = exc
                if attempt < retries - 1:
                    time.sleep(2 ** attempt)
                    continue
                raise WikiError(f"Réseau: {exc}") from exc

        raise WikiError(f"Échec après {retries} tentatives: {last_error}")

    # ------------------------------------------------------------- Découverte
    def all_pages(self, limit: int | None = None) -> list[dict]:
        """Liste les pages de l'espace principal, avec cache."""
        cache_file = self.cache_dir / "allpages.json"
        if cache_file.exists() and not self.refresh:
            pages = json.loads(cache_file.read_text(encoding="utf-8"))
            return pages[:limit] if limit else pages

        pages: list[dict] = []
        cont: str | None = None
        while True:
            params = {
                "action": "query",
                "list": "allpages",
                "apnamespace": 0,
                "aplimit": 500,
                "apfilterredir": "nonredirects",
            }
            if cont:
                params["apcontinue"] = cont
            payload = self._request(params)
            pages.extend(payload["query"]["allpages"])
            cont = payload.get("continue", {}).get("apcontinue")
            if not cont or (limit and len(pages) >= limit):
                break

        if limit:
            pages = pages[:limit]
        cache_file.write_text(
            json.dumps(pages, ensure_ascii=False, indent=0), encoding="utf-8"
        )
        return pages

    # --------------------------------------------------------------- Contenu
    def fetch_titles(self, titles: Iterable[str]) -> dict[str, dict]:
        """Récupère le wikitext de pages par lots de 50, avec cache par titre."""
        wanted = [t for t in dict.fromkeys(titles) if t]
        result: dict[str, dict] = {}
        missing: list[str] = []

        for title in wanted:
            path = self.pages_dir / f"{_cache_key(title)}.json"
            if path.exists() and not self.refresh:
                result[title] = json.loads(path.read_text(encoding="utf-8"))
            else:
                missing.append(title)

        for start in range(0, len(missing), BATCH_SIZE):
            batch = missing[start : start + BATCH_SIZE]
            payload = self._request(
                {
                    "action": "query",
                    "prop": "revisions",
                    "rvslots": "main",
                    "rvprop": "ids|timestamp|content",
                    "titles": "|".join(batch),
                    "redirects": 1,
                }
            )
            query = payload.get("query", {})

            # MediaWiki peut normaliser/rediriger un titre : on suit la correspondance.
            alias: dict[str, str] = {}
            for item in query.get("normalized", []):
                alias[item["from"]] = item["to"]
            for item in query.get("redirects", []):
                alias[item["from"]] = item["to"]

            by_title = {page["title"]: page for page in query.get("pages", [])}
            for requested in batch:
                resolved = alias.get(requested, requested)
                page = by_title.get(resolved) or by_title.get(requested)
                if not page or "missing" in page:
                    continue
                record = {
                    "title": page["title"],
                    "pageid": page["pageid"],
                    "revid": page["revisions"][0]["revid"],
                    "timestamp": page["revisions"][0]["timestamp"],
                    "content": page["revisions"][0]["slots"]["main"]["content"],
                }
                path = self.pages_dir / f"{_cache_key(requested)}.json"
                path.write_text(
                    json.dumps(record, ensure_ascii=False), encoding="utf-8"
                )
                result[requested] = record

        return result
