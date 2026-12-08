#!/usr/bin/env python3
"""Check that the objects in the Firefox Xcode project are sorted the way Xcode sorts them.

Xcode sorts the objects in every section of project.pbxproj by ID whenever it saves the
project. Objects added out of order, for example by hand or by a merge, get moved on the next
save, which adds unrelated changes to someone else's pull request.

Usage:
    python3 scripts/lint_pbxproj_order.py          Report sections that are out of order
    python3 scripts/lint_pbxproj_order.py --fix    Sort those sections in place
"""
import argparse
import re
import sys
from pathlib import Path

PROJECT_FILE = Path(__file__).resolve().parents[1] / "firefox-ios/Client.xcodeproj/project.pbxproj"

# Matches a whole section, capturing its name and the objects inside it:
#   /* Begin PBXBuildFile section */
#   ...
#   /* End PBXBuildFile section */
SECTION = re.compile(r"/\* Begin (\w+) section \*/\n(.*?)/\* End \1 section \*/", re.DOTALL)

# Matches the first line of an object, capturing its ID. The comment is optional:
#   3B4AA6F31B1B6A2900B4F0B9 /* Info.plist */ = {isa = PBXFileReference; ... };
#   F84B21B51A090F8100AAB793 = {
OBJECT_START = re.compile(r"^\t\t([0-9A-Z]+)(?: /\* .*? \*/)? = ", re.MULTILINE)


def looks_like_object_start(line):
    """Objects start at two tabs of indentation. Deeper lines and closing braces are inside an object."""
    return line.startswith("\t\t") and not line.startswith(("\t\t\t", "\t\t}"))


def split_into_objects(section_name, body):
    """Split a section's body into (ID, text) pairs. Each text keeps every line of its object."""
    for line in body.splitlines():
        if looks_like_object_start(line) and not OBJECT_START.match(line):
            raise ValueError(f"Could not read this {section_name} object: {line.strip()}")

    starts = list(OBJECT_START.finditer(body))
    if starts and starts[0].start() != 0:
        raise ValueError(f"Unexpected text before the first {section_name} object")

    objects = []
    for index, start in enumerate(starts):
        is_last = index == len(starts) - 1
        end = len(body) if is_last else starts[index + 1].start()
        objects.append((start.group(1), body[start.start():end]))

    ids = [object_id for object_id, _ in objects]
    if len(set(ids)) != len(ids):
        raise ValueError(f"Duplicate object ID in {section_name}")

    return objects


def sort_project(project_text):
    """Return the project text with every section sorted by ID, and the names of the sections that moved."""
    unsorted_sections = []

    def sort_section(match):
        section_name, body = match.group(1), match.group(2)
        objects = split_into_objects(section_name, body)
        sorted_objects = sorted(objects)
        if sorted_objects != objects:
            unsorted_sections.append(section_name)
        sorted_body = "".join(text for _, text in sorted_objects)
        return f"/* Begin {section_name} section */\n{sorted_body}/* End {section_name} section */"

    sorted_text = SECTION.sub(sort_section, project_text)
    return sorted_text, unsorted_sections


def main():
    parser = argparse.ArgumentParser(description="Check that Xcode project objects are sorted by ID")
    parser.add_argument("--fix", action="store_true", help="sort the objects in place")
    args = parser.parse_args()

    try:
        project_text = PROJECT_FILE.read_text(encoding="utf-8")
        sorted_text, unsorted_sections = sort_project(project_text)
    except (OSError, ValueError) as error:
        print(f"Could not check {PROJECT_FILE.name}: {error}", file=sys.stderr)
        return 1

    if not unsorted_sections:
        return 0

    section_list = ", ".join(unsorted_sections)
    if args.fix:
        PROJECT_FILE.write_text(sorted_text, encoding="utf-8")
        print(f"Sorted sections: {section_list}")
        return 0

    print(f"These sections of {PROJECT_FILE.name} are not sorted the way Xcode sorts them: {section_list}")
    print("To fix them, run: python3 scripts/lint_pbxproj_order.py --fix")
    return 1


if __name__ == "__main__":
    sys.exit(main())
