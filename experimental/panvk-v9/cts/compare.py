#!/usr/bin/env python3
"""Compare a deqp-runner results.csv with FourFectVK's per-case result.json.

Usage: compare.py OURS_results.csv THEIRS_result.json [--list STATUS->STATUS]

Prints both totals, then a transition table (their status -> ours). With
--list, prints the cases for one transition, e.g. --list "Pass->Fail".
deqp-runner writes Crash/Timeout/Missing/Flake as well as Pass/Fail/
NotSupported/Skip; FourFectVK's records use Pass/Fail/NotSupported.
"""
import collections
import csv
import json
import sys


def main():
    ours_path, theirs_path = sys.argv[1], sys.argv[2]
    want = sys.argv[4] if len(sys.argv) > 4 and sys.argv[3] == "--list" else None

    ours = {r[0]: r[1] for r in csv.reader(open(ours_path)) if len(r) > 1}
    theirs = dict(json.load(open(theirs_path))["records"])

    print("ours:  ", dict(collections.Counter(ours.values()).most_common()))
    print("theirs:", dict(collections.Counter(theirs.values()).most_common()))

    trans = collections.defaultdict(list)
    for case, t in theirs.items():
        trans[f"{t}->{ours.get(case, 'NotRun')}"].append(case)

    if want:
        for case in sorted(trans.get(want, [])):
            print(case)
        return

    print()
    for key, cases in sorted(trans.items(), key=lambda kv: -len(kv[1])):
        print(f"{key:28} {len(cases)}")


if __name__ == "__main__":
    main()
