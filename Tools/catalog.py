"""Build the offline catalog from the USDA FNDDS 2021–2023 CSV archive."""
import csv
import io
import json
import pathlib
import sys
import zipfile

with zipfile.ZipFile(sys.argv[1]) as archive:
    def read(name):
        path = next(p for p in archive.namelist() if p.endswith("/" + name + ".csv"))
        with archive.open(path) as data:
            yield from csv.DictReader(io.TextIOWrapper(data, encoding="utf-8-sig"))

    fields = {"208": "calories", "203": "protein", "205": "carbs", "204": "fat"}
    foods = {r["fdc_id"]: {"name": r["description"], "id": r["fdc_id"]}
             for r in read("food")}
    for row in read("food_nutrient"):
        key = fields.get(row["nutrient_id"])
        if key and row["amount"]:
            foods[row["fdc_id"]][key] = float(row["amount"])
    results = [f for f in foods.values() if all(k in f for k in fields.values())]
    assert len(results) > 1000
    print(len(results), "foods")
    path = pathlib.Path(__file__).resolve().parents[1] / "App" / "Foods.json"
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(results, separators=(",", ":")), encoding="utf8")
