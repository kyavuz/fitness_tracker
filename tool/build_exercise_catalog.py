#!/usr/bin/env python3
"""Builds assets/exercise_muscles.json from three openly licensed sources.

Usage: python3 tool/build_exercise_catalog.py [--cache DIR]

Downloads are cached in DIR (default: build/catalog_sources). free-exercise-db
and MoveKit are pinned to a commit; wger is a live API, so delete its cached
file to refresh it. Only text metadata is used, never images or videos.
"""
import argparse
import json
import re
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FED_COMMIT = "f00c92c7dcf1216a928a52c3706c7ce8e2f71ed5"
MOVEKIT_COMMIT = "8a7108cf46e8b4fd39ec57863f7898094279d541"
URLS = {
    "free-exercise-db.json": "https://raw.githubusercontent.com/yuhonas/"
    f"free-exercise-db/{FED_COMMIT}/dist/exercises.json",
    "movekit.json": "https://raw.githubusercontent.com/movekit-dev/"
    f"exercise-database/{MOVEKIT_COMMIT}/data/exercises.json",
    "wger.json": "https://wger.de/api/v2/exerciseinfo/?limit=2000&format=json",
}

# The app's muscle groups. None means the app has no region for that muscle.
MUSCLES = {name: name for name in (
    "abdominals", "abductors", "adductors", "biceps", "calves", "chest",
    "forearms", "glutes", "hamstrings", "lats", "lower back", "middle back",
    "neck", "quadriceps", "shoulders", "traps", "triceps",
)}
MUSCLES.update({
    # MoveKit
    "Core": "abdominals", "Shoulders": "shoulders", "Glutes": "glutes",
    "Quadriceps": "quadriceps", "Hamstrings": "hamstrings",
    "Triceps": "triceps", "Trapezius": "traps", "Back": "middle back",
    "Biceps": "biceps", "Calves": "calves", "Chest": "chest",
    "Forearms": "forearms", "Lower Back": "lower back",
    "Adductors": "adductors", "Neck": "neck", "Tibialis": None,
    # wger
    "Anterior deltoid": "shoulders", "Gluteus maximus": "glutes",
    "Rectus abdominis": "abdominals", "Latissimus dorsi": "lats",
    "Quadriceps femoris": "quadriceps", "Triceps brachii": "triceps",
    "Biceps brachii": "biceps", "Pectoralis major": "chest",
    "Biceps femoris": "hamstrings", "Obliquus externus abdominis": "obliques",
    "Gastrocnemius": "calves", "Soleus": "calves", "Brachialis": "biceps",
    "Serratus anterior": None,
})

# Source value -> standard equipment (None: not worth recording).
EQUIPMENT = {
    # free-exercise-db
    "barbell": "barbell", "dumbbell": "dumbbell", "other": "other",
    "body only": "bodyweight", "cable": "cable", None: None,
    "machine": "machine", "kettlebells": "kettlebell", "bands": "band",
    "medicine ball": "medicine ball", "exercise ball": "exercise ball",
    "foam roll": "foam roller", "e-z curl bar": "ez bar",
    # MoveKit
    "Bodyweight": "bodyweight", "Dumbbell": "dumbbell", "Bench": "bench",
    "Barbell": "barbell", "Machine": "machine", "Cable Machine": "cable",
    "TRX": "suspension", "Kettlebell": "kettlebell", "Box": "other",
    "Band": "band", "Pull-up Bar": "pull-up bar", "Weight Plate": "plate",
    "Chair": "other", "Wall": None, "Squat Rack": None, "Towel": "other",
    "Dip Bars": "dip bars", "Bicycle": "other", "Landmine": "landmine",
    "Pole": "other", "Stability Ball": "exercise ball", "Slider": "other",
    "Backpack": "other", "Medicine Ball": "medicine ball", "Sled": "other",
    "Battle Ropes": "other", "Dowel": "other", "Foam Roller": "foam roller",
    "Wrist Roller": "other",
    # wger
    "none (bodyweight exercise)": "bodyweight", "Cable machine": "cable",
    "Pull-up bar": "pull-up bar", "Resistance band": "band",
    "SZ-Bar": "ez bar", "Incline bench": "bench", "Gym mat": None,
    "Swiss Ball": "exercise ball",
}
# Equipment that tells two exercises with the same name apart.
IMPLEMENTS = {
    "barbell", "dumbbell", "cable", "machine", "smith machine", "kettlebell",
    "band", "ez bar", "bodyweight", "suspension", "medicine ball",
}
FED_TYPES = {
    "strength": "strength", "stretching": "stretching",
    "plyometrics": "plyometric", "powerlifting": "powerlifting",
    "olympic weightlifting": "olympic", "strongman": "strongman",
    "cardio": "cardio",
}
WORD_ALIASES = {
    "db": "dumbbell", "bb": "barbell", "dumbell": "dumbbell", "latt": "lat",
    "peck": "pec", "flye": "fly", "flys": "fly",
}


def normalize(name):
    """Keep in sync with _normalizeExerciseName in lib/muscle_support.dart."""
    text = name.lower()
    for source, target in zip("ışğüöç", "isguoc"):
        text = text.replace(source, target)
    text = re.sub(r"[^a-z0-9]+", " ", text).strip()
    text = re.sub(r"\b(push|pull) (up|down)(s?)\b", r"\1\2\3", text)
    words = []
    for word in text.split():
        if len(word) > 4 and word.endswith("s") and not word.endswith("ss"):
            word = word[:-1]
        words.append(WORD_ALIASES.get(word, word))
    return " ".join(words)


def key(name):
    """Duplicate-detection key: like normalize, but ignores word order."""
    return " ".join(sorted(normalize(name).split()))


def clean(name):
    return re.sub(r"\s+", " ", name).strip()


def muscles(names, exclude=()):
    result = []
    for name in names:
        muscle = "obliques" if name == "obliques" else MUSCLES[name]
        if muscle and muscle not in result and muscle not in exclude:
            result.append(muscle)
    return result


def record(id, name, aliases, primary, secondary, equipment, type, source):
    primary = muscles(primary)
    gear = sorted({EQUIPMENT[item] for item in equipment} - {None})
    if "smith" in normalize(name).split():
        gear = sorted(set(gear) - {"machine", "barbell"} | {"smith machine"})
    return {
        "id": id,
        "name": clean(name),
        "aliases": [clean(alias) for alias in aliases if clean(alias)],
        "primaryMuscles": primary,
        "secondaryMuscles": muscles(secondary, primary),
        # None of the current sources distinguishes tertiary muscles.
        "tertiaryMuscles": [],
        "equipment": gear,
        "type": type,
        "sources": [source],
    }


def fed_records(rows):
    for row in rows:
        yield record(
            row["id"], row["name"], [], row["primaryMuscles"],
            row["secondaryMuscles"], [row["equipment"]],
            FED_TYPES[row["category"]],
            {"source": "free-exercise-db", "id": row["id"],
             "license": "Unlicense"},
        )


def movekit_records(data):
    patterns = {"Mobility": "mobility", "Stretch": "stretching",
                "Cardio": "cardio", "Plyometric": "plyometric"}
    for row in data["exercises"]:
        type = next((patterns[p] for p in row["movementPattern"]
                     if p in patterns), "strength")
        yield record(
            f"mk_{row['slug']}", row["name"], row["aliases"],
            row["primaryMuscles"], row["secondaryMuscles"], row["equipment"],
            type,
            {"source": "MoveKit", "id": row["slug"], "license": "CC BY 4.0"},
        )


def wger_records(data):
    if data["next"]:
        raise SystemExit("wger returned more than one page; add paging.")
    for row in data["results"]:
        english = next(
            (t for t in row["translations"] if t["language"] == 2), None)
        if english is None or "(custom)" in english["name"].lower():
            continue
        authors = [row["license_author"], english["license_author"],
                   *row["author_history"], *english["author_history"]]
        name = english["name"]
        type = ("cardio" if row["category"]["name"] == "Cardio"
                else "stretching" if "stretch" in name.lower() else "other")
        yield record(
            f"wger_{row['id']}", name,
            [a["alias"] for a in english.get("aliases", [])],
            [m["name"] for m in row["muscles"]],
            [m["name"] for m in row["muscles_secondary"]],
            [e["name"] for e in row["equipment"]],
            type,
            {"source": "wger", "id": str(row["id"]),
             "license": row["license"]["short_name"],
             "authors": sorted({a for a in authors if a})},
        )


def same_equipment(a, b):
    first = set(a["equipment"]) & IMPLEMENTS
    second = set(b["equipment"]) & IMPLEMENTS
    return not first or not second or bool(first & second)


def same_muscles(a, b):
    return bool(set(a["primaryMuscles"]) & set(b["primaryMuscles"]))


def merge(catalog, incoming, forced):
    """Adds incoming records, folding duplicates into existing entries.

    The same name with compatible equipment is one exercise, even if sources
    disagree on muscles. A match through a source alias is weaker evidence,
    so it also needs a shared primary muscle.
    """
    names, aliases = {}, {}

    def register(entry):
        for index, values in ((names, [entry["name"]]),
                              (aliases, entry["aliases"])):
            for value in values:
                bucket = index.setdefault(key(value), [])
                if entry not in bucket:
                    bucket.append(entry)

    def find(item):
        own = key(item["name"])
        # Hand-written overrides win.
        if own in forced:
            return forced[own]
        for entry in names.get(own, []):
            if same_equipment(entry, item):
                return entry
        others = [e for a in item["aliases"] for e in names.get(key(a), [])]
        for entry in aliases.get(own, []) + others:
            if same_equipment(entry, item) and same_muscles(entry, item):
                return entry
        return None

    for entry in catalog:
        register(entry)
    for item in incoming:
        if not item["primaryMuscles"] or not normalize(item["name"]):
            continue
        target = find(item)
        if target is None:
            # Same name, different equipment: say which one this is.
            if key(item["name"]) in names:
                label = ", ".join(sorted(set(item["equipment"]) & IMPLEMENTS))
                item["name"] = f"{item['name']} ({label})"
                target = find(item)
        if target is None:
            catalog.append(item)
            register(item)
            continue
        target["aliases"] += [item["name"], *item["aliases"]]
        target["sources"] += item["sources"]
        if not target["equipment"]:
            target["equipment"] = item["equipment"]
        register(target)


def finalize_aliases(catalog, overrides):
    """Drops aliases that repeat a name or point at more than one exercise."""
    names = {normalize(entry["name"]) for entry in catalog}
    manual = {normalize(a): name for name, aliases in overrides.items()
              for a in aliases}
    owners = {}
    for entry in catalog:
        for alias in entry["aliases"]:
            owners.setdefault(normalize(alias), set()).add(entry["id"])
    for entry in catalog:
        kept = {}
        for alias in overrides.get(entry["name"], []) + entry["aliases"]:
            norm = normalize(alias)
            if not norm or norm in names:
                continue
            owner = manual.get(norm)
            if owner is not None and owner != entry["name"]:
                continue
            if owner is None and len(owners[norm]) > 1:
                continue
            kept.setdefault(norm, alias)
        entry["aliases"] = sorted(kept.values())


def load(cache, filename):
    path = cache / filename
    if not path.exists():
        print("Downloading", URLS[filename])
        request = urllib.request.Request(
            URLS[filename], headers={"User-Agent": "catalog-builder"})
        with urllib.request.urlopen(request, timeout=180) as response:
            path.write_bytes(response.read())
    return json.loads(path.read_text(encoding="utf-8"))


def write_attributions(catalog, path):
    lines = [
        "# Exercise attributions (wger)",
        "",
        "Generated by tool/build_exercise_catalog.py. Entries below include",
        "data from https://wger.de, adapted: muscle and equipment names were",
        "mapped to this app's vocabulary and duplicates were merged.",
        "",
        "Licenses: CC BY-SA 3.0 https://creativecommons.org/licenses/by-sa/3.0/",
        "CC BY-SA 4.0 https://creativecommons.org/licenses/by-sa/4.0/",
        "CC0 https://creativecommons.org/publicdomain/zero/1.0/",
        "",
    ]
    for entry in catalog:
        for source in entry["sources"]:
            if source["source"] != "wger":
                continue
            authors = ", ".join(source["authors"]) or "wger.de contributors"
            lines.append(
                f"- {entry['name']} | {authors} | {source['license']} | "
                f"https://wger.de/en/exercise/{source['id']}/view")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path,
                        default=ROOT / "build" / "catalog_sources")
    cache = parser.parse_args().cache
    cache.mkdir(parents=True, exist_ok=True)
    overrides = json.loads(
        (ROOT / "tool" / "catalog_overrides.json").read_text(encoding="utf-8"))

    # Every free-exercise-db id is kept: users' saved mappings refer to them.
    catalog = list(fed_records(load(cache, "free-exercise-db.json")))
    by_name = {entry["name"]: entry for entry in catalog}
    forced = {}
    for name, aliases in overrides.items():
        if name not in by_name:
            raise SystemExit(f"Override target not found: {name}")
        by_name[name]["aliases"] += aliases
        for alias in [name, *aliases]:
            forced[key(alias)] = by_name[name]

    merge(catalog, movekit_records(load(cache, "movekit.json")), forced)
    merge(catalog, wger_records(load(cache, "wger.json")), forced)
    finalize_aliases(catalog, overrides)
    catalog.sort(key=lambda entry: (entry["name"].lower(), entry["id"]))

    (ROOT / "assets" / "exercise_muscles.json").write_text(
        json.dumps(catalog, ensure_ascii=False, indent=1) + "\n",
        encoding="utf-8")
    write_attributions(
        catalog, ROOT / "assets" / "licenses" / "EXERCISE_ATTRIBUTIONS.md")

    counts = {}
    for entry in catalog:
        for source in {s["source"] for s in entry["sources"]}:
            counts[source] = counts.get(source, 0) + 1
    merged = sum(len(entry["sources"]) > 1 for entry in catalog)
    print(f"{len(catalog)} exercises, {merged} merged, by source: {counts}")


if __name__ == "__main__":
    main()
