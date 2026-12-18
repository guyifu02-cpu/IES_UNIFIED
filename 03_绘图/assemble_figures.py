"""把本次生成的图及中英文题注放到独立 Word 样张。只需 python-docx。"""
import argparse
import csv
from pathlib import Path
from struct import unpack

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt


def paragraph(doc, keep=True):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    fmt = p.paragraph_format
    fmt.first_line_indent = fmt.left_indent = fmt.right_indent = Pt(0)
    fmt.space_before = fmt.space_after = Pt(0)
    fmt.keep_together = True
    fmt.keep_with_next = keep
    fmt.line_spacing = 1.25
    return p


def text_run(p, value):
    r = p.add_run(value)
    r.font.name = "Times New Roman"
    r.font.size = Pt(10.5)
    r.bold = True
    r._element.get_or_add_rPr().rFonts.set(qn("w:eastAsia"), "宋体")
    return r


def assemble(folder):
    doc = Document()
    section = doc.sections[0]
    section.page_width, section.page_height = Cm(21), Cm(29.7)
    section.left_margin = section.right_margin = Cm(3)
    section.top_margin = section.bottom_margin = Cm(3)
    doc.settings.element.append(OxmlElement("w:doNotAutoCompressPictures"))
    with (folder / "captions.tsv").open(encoding="utf-8-sig", newline="") as f:
        entries = list(csv.DictReader(f, delimiter="\t"))
    if not entries:
        raise ValueError("Empty captions.tsv")
    seen = set()
    for row in entries:
        n = int(row["id"])
        if n in seen or row["file"] != f"Fig3-{n:02d}":
            raise ValueError(f"Figure ID mismatch or duplicate: {n}")
        seen.add(n)
        width, height = float(row["width_cm"]), float(row["height_cm"])
        image = folder / (row["file"] + ".png")
        with image.open("rb") as f:
            header = f.read(24)
        w, h = unpack(">II", header[16:24])
        if width > 15 or abs(w / h * height - width) > 0.05:
            raise ValueError(f"Unexpected figure dimensions: {image.name}")
        p = paragraph(doc)
        p.paragraph_format.line_spacing = 1.0
        p.add_run().add_picture(str(image), width=Cm(width))
        text_run(paragraph(doc), f"图3-{n}  {row['zh']}")
        text_run(paragraph(doc, keep=False), f"Figure 3-{n}.  {row['en']}")
        # 题注下空一行；不把下一幅图强制绑定在同一页。
        gap = paragraph(doc, keep=False)
        gap.paragraph_format.line_spacing = Pt(13.125)
    out = folder / "第三章插图样张.docx"
    doc.save(out)
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", nargs="?", type=Path,
                        default=Path(__file__).resolve().parents[1] / "05_图" / "第三章")
    print(assemble(parser.parse_args().folder))
