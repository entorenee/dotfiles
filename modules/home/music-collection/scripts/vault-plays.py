"""Fill plays/last_played on vinyl Releases/ notes from the ListenBrainz listen
cache, and rating on CD/digital notes from beets. Dry-run unless --write.

Vinyl plays come from Vinyl Scrobbler via Last.fm, the only Last.fm source, so
a Last.fm-imported listen is taken to be vinyl. Those listens carry no usable
release MBID, so they are matched to notes by name: a note's `scrobble_as`
("Artist - Album", as Last.fm spells it) overrides its artist and album.
A play is a session: listens of one record with no gap over SESSION_GAP.

beets owns CD/digital ratings (album_rating, matched on release group) and
overwrites vault edits. Vinyl ratings are left alone.

Only changed keys are rewritten, so Syncthing sees no churn on a quiet day.

Env: LISTENS (lb-listens' listens.jsonl), RELEASES_DIR.
Usage: vault-plays.py [--write]"""

import datetime
import json
import os
import re
import subprocess
import sys
import unicodedata
from collections import defaultdict
from pathlib import Path

LASTFM = "ListenBrainz lastfm importer v2"
SESSION_GAP = 90 * 60


def frontmatter(text):
    """Values between the first two `---` lines, JSON-quoted strings decoded."""
    lines = text.splitlines()
    fm = {}
    if not lines or lines[0] != "---":
        return fm
    for line in lines[1:]:
        if line == "---":
            break
        key, sep, value = line.partition(":")
        value = value.strip()
        if value.startswith('"'):
            try:
                value = json.loads(value)
            except ValueError:
                pass
        if sep and key not in fm:
            fm[key] = value
    return fm


def set_keys(text, values):
    """Set `key: value` lines in the first frontmatter block, inserting missing
    keys before its closing `---`. Every other byte is left alone."""
    lines = text.splitlines(keepends=True)
    if not lines or lines[0].rstrip("\r\n") != "---":
        return text
    end = next((i for i in range(1, len(lines))
                if lines[i].rstrip("\r\n") == "---"), None)
    if end is None:
        return text
    eol = lines[0][3:] or "\n"
    missing = dict(values)
    for i in range(1, end):
        key = lines[i].partition(":")[0]
        if key in missing:
            body = lines[i].rstrip("\r\n")
            ending = lines[i][len(body):]
            lines[i] = f"{key}: {missing.pop(key)}".rstrip() + ending
    lines[end:end] = [f"{k}: {v}".rstrip() + eol for k, v in missing.items()]
    return "".join(lines)


def norm(s):
    s = unicodedata.normalize("NFKD", s)
    s = "".join(c for c in s if not unicodedata.combining(c)).casefold()
    s = re.sub(r"[^\w]+", " ", s.replace("&", " and ")).strip()
    return re.sub(r"^the ", "", s)


def unparen(s):
    return norm(re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", s))


def contains(a, b):
    """b appears in a as whole words."""
    return f" {b} " in f" {a} "


def credits(artist):
    parts = re.split(r"[,;/&∙·]| and | feat\.? | with ", artist, flags=re.I)
    return [p for p in map(norm, parts) if p]


def same_artist(listen_artist, note_artist):
    """Any credited name in common, by containment or surname, so "Antonín
    Dvořák" meets "Dvořák ∙ Ginastera ∙ Sarasate, Hilary Hahn, …"."""
    for a in credits(listen_artist):
        for b in credits(note_artist):
            if contains(a, b) or contains(b, a) or a.split()[-1] == b.split()[-1]:
                return True
    return False


def album_tiers(listen_album, note_album):
    """0 exact, 1 equal without (…)/[…] qualifiers, 2 word-prefix, else None.
    Lower tiers win, so "American Idiot" prefers a note so named over
    "American Idiot 20"."""
    a, b = norm(listen_album), norm(note_album)
    if a == b:
        return 0
    if unparen(listen_album) == unparen(note_album):
        return 1
    if a and b and (b.startswith(a + " ") or a.startswith(b + " ")):
        return 2
    return None


def match(artist, album, notes):
    """The one note these Last.fm names belong to, or a reason there is none."""
    la = norm(artist)
    pinned = [n for n in notes if n["pin"]
              and n["pin"] == (la, norm(album))]
    if pinned:
        return pinned[0], None
    best = {}
    for n in notes:
        if n["pin"]:
            continue
        if not same_artist(artist, n["artist"]):
            continue
        tier = album_tiers(album, n["album"])
        if tier is not None:
            best.setdefault(tier, []).append(n)
    if not best:
        return None, "no note"
    found = best[min(best)]
    if len(found) > 1:
        return None, ("ambiguous, set scrobble_as on one of: "
                      + ", ".join(n["path"].name for n in found))
    return found[0], None


def load_notes(releases):
    notes = []
    for path in sorted(releases.glob("*.md")):
        text = path.read_text()
        fm = frontmatter(text)
        pin = None
        if fm.get("scrobble_as"):
            artist, sep, album = fm["scrobble_as"].partition(" - ")
            if not sep:
                print(f"scrobble_as needs 'Artist - Album': {path.name}")
            pin = (norm(artist), norm(album)) if sep else None
        notes.append({"path": path, "text": text, "fm": fm, "pin": pin,
                      "artist": fm.get("artist", ""), "album": fm.get("album", "")})
    return notes


def vinyl_plays(listens_path, vinyl):
    """note path → (plays, last_played), plus unmatched Last.fm albums."""
    groups = defaultdict(list)
    with open(listens_path, encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            listen = json.loads(line)
            tm = listen["track_metadata"]
            info = tm.get("additional_info") or {}
            if info.get("submission_client") != LASTFM or not tm.get("release_name"):
                continue
            groups[(tm["artist_name"], tm["release_name"])].append(listen["listened_at"])

    by_note, unmatched = defaultdict(list), []
    for (artist, album), times in groups.items():
        note, why = match(artist, album, vinyl)
        if note:
            by_note[note["path"]].extend(times)
        else:
            unmatched.append(f"{artist} - {album} ({len(times)} listens): {why}")

    plays = {}
    for path, times in by_note.items():
        times.sort()
        sessions = 1 + sum(b - a > SESSION_GAP for a, b in zip(times, times[1:]))
        last = datetime.datetime.fromtimestamp(times[-1]).date().isoformat()
        plays[path] = (str(sessions), last)
    return plays, unmatched


def beets_ratings():
    """release group → album_rating ("" when unrated); None for a release
    group whose albums disagree."""
    out = subprocess.run(
        ["beet", "ls", "-a", "-f",
         "$mb_releasegroupid\t%ifdef{album_rating,$album_rating}"],
        capture_output=True, text=True, check=True).stdout
    ratings = {}
    for line in out.splitlines():
        rg, _, rating = line.partition("\t")
        if not rg:
            continue
        ratings[rg] = rating if ratings.get(rg, rating) == rating else None
    return ratings


def main():
    write = "--write" in sys.argv[1:]
    listens = Path(os.environ["LISTENS"])
    if not listens.exists() or listens.stat().st_size == 0:
        sys.exit(f"vault-plays: no listen cache at {listens}; run lb-listens first")
    notes = load_notes(Path(os.environ["RELEASES_DIR"]))

    vinyl = [n for n in notes if n["fm"].get("format") == "vinyl"]
    plays, unmatched = vinyl_plays(listens, vinyl)
    ratings = beets_ratings()

    updates = {}
    for n in vinyl:
        count, last = plays.get(n["path"], ("", ""))
        updates[n["path"]] = {"plays": count, "last_played": last}
    for n in notes:
        if n["fm"].get("format") in ("cd", "digital"):
            rg = n["fm"].get("releasegroup", "")
            if rg not in ratings:
                continue
            if ratings[rg] is None:
                print(f"beets ratings disagree for release group {rg}: {n['path'].name}")
                continue
            updates[n["path"]] = {"rating": ratings[rg]}

    changed = 0
    for n in notes:
        values = updates.get(n["path"])
        if not values:
            continue
        diff = {k: v for k, v in values.items() if n["fm"].get(k, "") != v}
        if not diff:
            continue
        changed += 1
        if write:
            n["path"].write_text(set_keys(n["text"], diff))
        else:
            print(f"{n['path'].name}: " + ", ".join(
                f"{k} {n['fm'].get(k, '')!r} → {v!r}" for k, v in diff.items()))

    for line in sorted(unmatched):
        print(f"unmatched Last.fm album: {line}")
    unplayed = sorted(n["path"].name for n in vinyl if n["path"] not in plays)
    print(f"{len(plays)}/{len(vinyl)} vinyl notes have plays; "
          f"{len(unplayed)} without: {', '.join(unplayed)}")
    print(f"{'updated' if write else 'would update'} {changed} notes")


if __name__ == "__main__":
    main()
