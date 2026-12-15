#!/usr/bin/env python3
"""Build standalone publication-grade PDF report from report/report.html using headless Chrome.

Zero external Python dependencies (stdlib only + system Google Chrome).
Usage: python3 report/build_pdf.py
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
HTML_PATH = os.path.join(HERE, "report.html")
PDF_PATH = os.path.join(HERE, "liitos-track01-report.pdf")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def main():
    if not os.path.exists(HTML_PATH):
        sys.exit(f"missing {HTML_PATH}")
    if not os.path.exists(CHROME):
        sys.exit(f"missing Chrome binary at {CHROME}")
    cmd = [
        CHROME,
        "--headless=new",
        "--disable-gpu",
        "--no-sandbox",
        "--no-pdf-header-footer",
        f"--print-to-pdf={PDF_PATH}",
        f"file://{HTML_PATH}",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    if res.returncode != 0 or not os.path.exists(PDF_PATH):
        sys.exit(f"Chrome print-to-pdf failed ({res.returncode}): {res.stderr}")
    size = os.path.getsize(PDF_PATH)
    print(f"Generated {PDF_PATH} ({size:,} bytes)")


if __name__ == "__main__":
    main()
