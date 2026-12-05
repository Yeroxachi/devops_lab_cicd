"""Builds docs/report.docx from the screenshot list in docs/SCREENSHOTS.md.

Each "## N. Title" heading becomes a section; the image referenced under it
(screenshots/NN-name.png) is inserted scaled to the page width. A missing
image is replaced with a visible placeholder so the gap is easy to spot.

Usage: python docs/build_report.py [output.docx]
"""
import re
import sys
from pathlib import Path

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.image.image import Image
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

DOCS = Path(__file__).resolve().parent
SOURCE = DOCS / "SCREENSHOTS.md"
MAX_WIDTH = Cm(17)    # A4 width minus 2 cm margins
MAX_HEIGHT = Cm(23)   # leaves room for the heading on the same page
FONT = "Calibri"


def sections(markdown):
    """Yields (title, image path) pairs in document order."""
    title = None
    for line in markdown.splitlines():
        heading = re.match(r"^##\s+(.+)$", line)
        image = re.match(r"^!\[[^\]]*\]\(([^)]+)\)", line)
        if heading:
            title = heading.group(1).strip()
        elif image and title:
            yield title, DOCS / image.group(1)
            title = None


def set_font(style, size, bold=False):
    style.font.name = FONT
    style.font.size = Pt(size)
    style.font.bold = bold
    style.font.color.rgb = RGBColor(0, 0, 0)
    # East Asian font slot is what Word uses for Cyrillic in some locales.
    style.element.rPr.rFonts.set(qn("w:eastAsia"), FONT)


def fit(path):
    """Returns (width, height) that fit inside the page box, keeping ratio."""
    img = Image.from_file(str(path))
    width, height = img.width, img.height
    scale = min(MAX_WIDTH / width, MAX_HEIGHT / height, 1.0)
    return int(width * scale), int(height * scale)


def build(output):
    doc = Document()
    section = doc.sections[0]
    section.page_width, section.page_height = Cm(21), Cm(29.7)
    for side in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
        setattr(section, side, Cm(2))

    set_font(doc.styles["Normal"], 11)
    heading = doc.styles["Heading 2"]
    set_font(heading, 14, bold=True)
    heading.paragraph_format.space_before = Pt(12)
    heading.paragraph_format.space_after = Pt(6)
    heading.paragraph_format.keep_with_next = True

    missing = []
    for index, (title, path) in enumerate(sections(SOURCE.read_text("utf-8"))):
        h = doc.add_heading(title, level=2)
        if index:
            h.paragraph_format.page_break_before = True
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        if path.is_file():
            width, height = fit(path)
            p.add_run().add_picture(str(path), width=width, height=height)
        else:
            missing.append(path.name)
            run = p.add_run(f"[нет скриншота: {path.relative_to(DOCS).as_posix()}]")
            run.italic = True
            run.font.color.rgb = RGBColor(0xC0, 0x00, 0x00)

    doc.save(output)
    print(f"Saved {output}")
    if missing:
        print(f"Missing {len(missing)} screenshot(s): " + ", ".join(missing))


if __name__ == "__main__":
    build(Path(sys.argv[1]) if len(sys.argv) > 1 else DOCS / "report.docx")
