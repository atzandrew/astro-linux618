#!/usr/bin/env python3
"""Extract the images and result text from a dEQP .qpa test log.

Usage: qpa-images.py LOG.qpa OUTDIR

For every test case in the log, writes OUTDIR/<case>/<n>-<image name>.png
(the Result/Reference/ErrorMask images dEQP logs with
--deqp-log-images=enable) and OUTDIR/<case>/result.txt with the case's
status and the <Text> lines. Stdlib only, so it runs on the Astro.
"""
import base64
import os
import re
import sys

CASE_RE = re.compile(r"#beginTestCaseResult (\S+)(.*?)#endTestCaseResult", re.S)
IMAGE_RE = re.compile(
    r'<Image Name="([^"]*)"[^>]*(?:CompressionMode|Format)="PNG"[^>]*>(.*?)</Image>',
    re.S)
TEXT_RE = re.compile(r"<Text>(.*?)</Text>", re.S)
RESULT_RE = re.compile(r'<Result StatusCode="([^"]+)">([^<]*)</Result>')


def main():
    log, outdir = sys.argv[1], sys.argv[2]
    data = open(log, encoding="utf-8", errors="replace").read()
    for case, body in CASE_RE.findall(data):
        d = os.path.join(outdir, case)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "result.txt"), "w") as f:
            for status, detail in RESULT_RE.findall(body):
                f.write(f"{status}: {detail}\n")
            for text in TEXT_RE.findall(body):
                f.write(text.strip() + "\n")
        for n, (name, b64) in enumerate(IMAGE_RE.findall(body)):
            safe = re.sub(r"[^A-Za-z0-9_.-]", "_", name) or "image"
            with open(os.path.join(d, f"{n:02d}-{safe}.png"), "wb") as f:
                f.write(base64.b64decode("".join(b64.split())))
        print(case, len(IMAGE_RE.findall(body)), "images")


if __name__ == "__main__":
    main()
