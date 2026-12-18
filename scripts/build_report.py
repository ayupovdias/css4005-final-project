import sys
from pathlib import Path

import markdown

ROOT = Path(__file__).resolve().parents[1]

CSS = """
@page { size: A4; margin: 18mm 16mm; }
html, body { background: #ffffff; color: #000000; }
body { font-family: Inter, "Helvetica Neue", Arial, sans-serif; font-size: 11pt; line-height: 1.45; }
h1 { font-size: 20pt; margin: 0 0 12pt; }
h2 { font-size: 14.5pt; margin: 20pt 0 8pt; padding-bottom: 3pt; border-bottom: 1px solid #000000; }
h3 { font-size: 12pt; margin: 14pt 0 6pt; }
p, li { margin: 4pt 0; }
table { border-collapse: collapse; width: 100%; margin: 8pt 0; font-size: 9.5pt; page-break-inside: auto; }
tr { page-break-inside: avoid; }
th, td { border: 1px solid #000000; padding: 3pt 5pt; text-align: left; vertical-align: top; }
th { font-weight: 600; }
code { font-family: "DejaVu Sans Mono", Menlo, Consolas, monospace; font-size: 9pt; }
pre { border: 1px solid #000000; padding: 6pt 8pt; white-space: pre-wrap; font-size: 9pt; }
img { max-width: 100%; border: 1px solid #000000; break-inside: avoid; }
h2, h3 { break-after: avoid; }
a { color: #000000; }
"""


def main() -> None:
    source = ROOT / "REPORT.md"
    target = ROOT / (sys.argv[1] if len(sys.argv) > 1 else "REPORT.html")
    body = markdown.markdown(source.read_text(encoding="utf-8"), extensions=["tables", "fenced_code"])
    head = f'<meta charset="utf-8"><title>CSS4005 Final Project Report</title><style>{CSS}</style>'
    page = f"<!doctype html><html><head>{head}</head><body>{body}</body></html>"
    target.write_text(page, encoding="utf-8")
    print(f"written {target}, open it in a browser and print to PDF")


if __name__ == "__main__":
    main()
