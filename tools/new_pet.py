#!/usr/bin/env python3
"""Scaffold a new pet pack by copying the slime sample.

Usage:
    python3 tools/new_pet.py <target-dir> [display-name] [--id slug]

The generated frames are placeholders — replace them with your own art.
"""
import argparse
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SOURCE = os.path.join(REPO, "Resources", "Pets", "slime")


def slugify(text):
    text = text.strip().lower()
    text = re.sub(r"[^a-z0-9]+", "-", text)
    return text.strip("-") or "my-pet"


def main():
    parser = argparse.ArgumentParser(description="Create a new desk-pet pack.")
    parser.add_argument("target", help="new pack directory")
    parser.add_argument("name", nargs="?", default=None, help="display name")
    parser.add_argument("--id", dest="pet_id", default=None, help="unique pet id")
    args = parser.parse_args()

    target = os.path.abspath(os.path.expanduser(args.target))
    if not os.path.isdir(SOURCE):
        sys.exit(f"sample pack not found: {SOURCE}")

    if os.path.exists(target) and os.listdir(target):
        sys.exit(f"target is not empty: {target}")
    os.makedirs(target, exist_ok=True)

    for entry in os.listdir(SOURCE):
        src = os.path.join(SOURCE, entry)
        dst = os.path.join(target, entry)
        if os.path.isdir(src):
            shutil.copytree(src, dst)
        else:
            shutil.copy2(src, dst)

    display_name = args.name or os.path.basename(target)
    pet_id = args.pet_id or slugify(os.path.basename(target))

    manifest_path = os.path.join(target, "pet.json")
    with open(manifest_path) as f:
        manifest = json.load(f)
    manifest["id"] = pet_id
    manifest["name"] = display_name
    manifest["author"] = os.environ.get("USER", "you")
    manifest["description"] = "Replace the placeholder frames with your own art."
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")

    print(f"created {target}")
    print(f"  id:   {pet_id}")
    print(f"  name: {display_name}")
    print()
    print("next:")
    print(f"  ./.build/release/DeskPet --validate-pet \"{target}\"")
    print(f"  ./.build/release/DeskPet --export-preview \"{target}\" /tmp/{pet_id}.png")
    print()
    print("then replace frames/ and install the folder into:")
    print("  ~/Library/Application Support/MacPet/Pets/")


if __name__ == "__main__":
    main()
