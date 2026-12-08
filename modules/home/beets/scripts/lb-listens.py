"""`lb-listens [--full]`: keeps a local copy of the ListenBrainz history.

Writes STATE_DIR/listens.jsonl (newest first) and listens.zip, shaped like a
ListenBrainz export so `beet lbimport -f` reads it without the network.

Each run refetches only the last WINDOW_DAYS and replaces that slice of the
cache. Listens arrive late (rockbox-scrobble and the Last.fm importer submit
days after listened_at, which is what the API orders by), and their MBID
mapping lands later still. Once a week, or with --full, the whole history is
refetched so listens deleted on ListenBrainz drop out.

Any failed request aborts before writing, so the cache is never truncated.

Env: LISTENBRAINZ_SECRET (YAML holding `username:`), STATE_DIR.
"""

import json
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile

API = "https://api.listenbrainz.org/1/user/{}/listens"
PAGE = 1000
WINDOW_DAYS = 30
FULL_EVERY_DAYS = 7
DAY = 86400


def username(secret_path):
    with open(secret_path, encoding="utf-8") as f:
        match = re.search(r"^\s*username:\s*['\"]?([^'\"\s]+)", f.read(), re.M)
    if not match:
        sys.exit(f"lb-listens: no username in {secret_path}")
    return match.group(1)


def get(url, params):
    request = urllib.request.Request(
        f"{url}?{urllib.parse.urlencode(params)}",
        headers={"User-Agent": "lb-listens"},
    )
    for attempt in range(5):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                body = json.load(response)
                remaining = response.headers.get("X-RateLimit-Remaining")
                reset_in = response.headers.get("X-RateLimit-Reset-In")
                if remaining == "0" and reset_in:
                    time.sleep(int(reset_in) + 1)
                return body["payload"]["listens"]
        except urllib.error.HTTPError as err:
            if err.code == 429 or err.code >= 500:
                time.sleep(int(err.headers.get("X-RateLimit-Reset-In") or 2**attempt) + 1)
                continue
            sys.exit(f"lb-listens: {err}")
        # ValueError: a body cut short mid-transfer doesn't parse.
        except (urllib.error.URLError, TimeoutError, ValueError) as err:
            if attempt == 4:
                sys.exit(f"lb-listens: {err}")
            time.sleep(2**attempt)
    sys.exit("lb-listens: ListenBrainz kept failing, cache unchanged")


def fetch(user, cutoff):
    """Every listen with listened_at >= cutoff, newest first."""
    url = API.format(urllib.parse.quote(user))
    listens, max_ts = [], None
    while True:
        params = {"count": PAGE}
        if max_ts is not None:
            params["max_ts"] = max_ts
        page = get(url, params)
        if not page:
            break
        listens.extend(x for x in page if x["listened_at"] >= cutoff)
        oldest = page[-1]["listened_at"]
        if oldest < cutoff:
            break
        # max_ts is exclusive: oldest + 1 keeps listens sharing the boundary
        # second that didn't fit on this page (repeats are deduplicated). A
        # page that is all one second would loop, so step past it.
        max_ts = oldest + 1 if max_ts != oldest + 1 else oldest
    return listens


def key(listen):
    return (listen["listened_at"], listen.get("recording_msid"))


def write_atomic(path, write):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".lb-listens-")
    try:
        with os.fdopen(fd, "wb") as f:
            write(f)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def main():
    state = os.environ["STATE_DIR"]
    os.makedirs(state, exist_ok=True)
    cache = os.path.join(state, "listens.jsonl")
    marker = os.path.join(state, "last-full")
    now = int(time.time())

    cached = []
    if os.path.exists(cache):
        with open(cache, encoding="utf-8") as f:
            cached = [json.loads(line) for line in f if line.strip()]

    last_full = 0
    if os.path.exists(marker):
        with open(marker, encoding="utf-8") as f:
            last_full = int(f.read().strip() or 0)

    full = "--full" in sys.argv[1:] or not cached or now - last_full >= FULL_EVERY_DAYS * DAY
    cutoff = 0 if full else now - WINDOW_DAYS * DAY

    fetched = fetch(username(os.environ["LISTENBRAINZ_SECRET"]), cutoff)
    if full and cached and not fetched:
        sys.exit("lb-listens: full fetch returned nothing, cache unchanged")

    merged = {key(x): x for x in cached if x["listened_at"] < cutoff}
    merged.update((key(x), x) for x in fetched)
    listens = sorted(merged.values(), key=lambda x: x["listened_at"], reverse=True)
    lines = "".join(json.dumps(x, ensure_ascii=False) + "\n" for x in listens).encode()

    write_atomic(cache, lambda f: f.write(lines))

    def write_zip(f):
        with zipfile.ZipFile(f, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("listens/all.jsonl", lines)

    write_atomic(os.path.join(state, "listens.zip"), write_zip)

    if full:
        write_atomic(marker, lambda f: f.write(f"{now}\n".encode()))

    mode = "full" if full else f"last {WINDOW_DAYS} days"
    print(f"lb-listens: {len(fetched)} fetched ({mode}), {len(listens)} cached")


if __name__ == "__main__":
    main()
