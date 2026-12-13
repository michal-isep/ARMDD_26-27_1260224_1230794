"""Builds Part2_FinalReport.md from the two report parts.

    python build_part2_report.py

Order: cover, introduction, Person A chapters 1-5 (ETL into the Staging Area),
all Person B chapters (Data Mart loading, SSAS, ...), Person A Power BI chapter,
Person B Power BI chapter if it exists (any chapter whose title contains "Power BI").
Chapters are renumbered in that order and all figures get one running number.
Run it again whenever one of the parts changes.
"""
import re
from pathlib import Path

DOC = Path(__file__).resolve().parent
PART_A = DOC / "Part2_Report_PersonA.md"
PART_B = DOC / "Part2_Report_PersonB.md"
PART_SSAS = DOC / "Part2_Report_SSAS.md"
PART_OPT = DOC / "Part2_Report_Optimizations.md"
OUT = DOC / "Part2_FinalReport.md"

COVER = """<div class="cover">
<p class="school">Instituto Superior de Engenharia do Porto<br>Departamento de Engenharia Informática</p>
<p class="course">MSc in Informatics Engineering<br><b>Armazéns de Dados (ARMDD)</b><br>2026/2027 – 1st semester</p>
<h1 class="title">MoreRhythm Data Mart</h1>
<p class="subtitle">Practical Work – Part 2<br>ETL with Integration Services, Analysis Services and Power BI</p>
<p class="authors">André Gonçalves – 1230794<br> Michal Binek – 1260224</p>
<p class="date">Porto, December 2026</p>
</div>

<style>
  table {
    font-size: 8.5px !important;
    width: 100% !important;
    table-layout: fixed !important;
    word-wrap: break-word !important;
    overflow-wrap: break-word !important;
  }
  th, td {
    padding: 4px 6px !important;
    overflow: hidden !important;
  }
</style>
"""

INTRO = """## Introduction

The report of Part 1 (revised version) is included at the beginning of this document; Part 2 starts after it.

Part 1 designed the MoreRhythm data mart: the architecture, the dimensional model, the Staging Area, the mapping
from the source and the data quality rules. This report describes **Part 2**, the implementation:

* the **Integration Services** project that extracts the operational data incrementally into the Staging Area,
  cleans it (with error tables for the rejected rows), removes duplicate customers, allocates the shipping costs
  to the invoice lines and converts every amount to euro;
* the packages that load the dimensions (with slowly changing dimensions) and the fact tables of the Data Mart;
* the **Analysis Services** project and the **Power BI** analyses built on the Data Mart.

The project has no absolute paths: servers, database names and the project folder come from project parameters.
All SQL scripts, packages and the Power BI files are in the GitHub repository `ARMDD_26-27_1260224_1230794`.
"""


CONCLUSION = """## {n}. Conclusions

The Integration Services project loads the MoreRhythm data mart from an empty server in one run of the master
package, and every later run only processes what changed in the source. The tests on new databases gave the
expected result: 26 source customers become 23 after the de-duplication, all 93 invoice lines reach `FactSales`
with their shipping share and EUR amounts (shipping 982.895, sales incl. VAT 48 358.43), no fact row points to a
missing dimension row, and a second run without changes extracts, inserts and updates nothing.

The main decisions of Part 1 were kept: a Staging Area with error tables for rejected rows, fuzzy matching to remove
duplicate customers, shipping allocated in proportion to the line totals, the euro as standard currency with the
rate of the invoice date, and slowly changing dimensions (Type 1 and Type 2). No absolute path is used: servers,
databases and the project folder come from project parameters.

The Analysis Services model offers the same Data Mart as a cube with measures in EUR and in the original currency and
the hierarchies needed by the analyses; its totals are equal to those of the Data Mart.

The Power BI analyses answer the questions of the brief and the team's own questions, and their totals were checked
against SQL queries on the Data Mart. Some required analyses are empty in this sample (no sales in week 6 or at
weekends); the report shows them with the filters relaxed to prove that the pages work.
"""


def body_of_a(text):
    """Drops the title and scope block before the first chapter."""
    return text[text.index("\n## 1.") + 1:]


def normalise_b(text):
    """Person B uses ### for chapters and #### for sections: shift to ## / ###."""
    text = re.sub(r"(?m)^### (\d+\. )", r"## \1", text)
    text = re.sub(r"(?m)^#### (\d+\.\d+ )", r"### \1", text)
    return text


def split_chapters(text):
    """Returns [(number, chunk)] for every '## N.' chapter."""
    parts = re.split(r"(?m)^(?=## \d+\.)", text)
    out = []
    for p in parts:
        m = re.match(r"## (\d+)\.", p)
        if m:
            out.append((int(m.group(1)), p.rstrip() + "\n"))
    return out


def renumber(chunk, old, new):
    chunk = re.sub(r"(?m)^## %d\." % old, "## %d." % new, chunk)
    chunk = re.sub(r"(?m)^(#{3,4}) %d\.(\d)" % old, r"\g<1> %d.\2" % new, chunk)
    return chunk


def is_power_bi(chunk):
    return "power bi" in chunk.splitlines()[0].lower()


def main():
    a = split_chapters(body_of_a(PART_A.read_text(encoding="utf-8")))
    b = split_chapters(normalise_b(PART_B.read_text(encoding="utf-8")))

    a_etl = [c for c in a if not is_power_bi(c[1])]
    a_pbi = [c for c in a if is_power_bi(c[1])]
    b_main = [c for c in b if not is_power_bi(c[1])]
    b_pbi = [c for c in b if is_power_bi(c[1])]
    ssas = split_chapters(PART_SSAS.read_text(encoding="utf-8")) if PART_SSAS.exists() else []
    opt = split_chapters(PART_OPT.read_text(encoding="utf-8")) if PART_OPT.exists() else []

    # Section references inside a part point to that part's own numbers.
    chapters, n = [], 0
    for tag, (old, chunk) in [("A", c) for c in a_etl] + [("B", c) for c in b_main] + [("S", c) for c in ssas] + \
                             [("A", c) for c in a_pbi] + [("B", c) for c in b_pbi] + [("S", c) for c in opt]:
        n += 1
        chapters.append((tag, renumber(chunk, old, n)))

    # One running figure number. Captions: "*Figure 12 – ...*" (A) or "> Figure X: ..." (B).
    fig_no, maps = 0, {"A": {}, "B": {}, "S": {}}
    cap = re.compile(r"(?m)^(\*Figure |> Figure )(\d+|[A-Z])\b")
    for tag, chunk in chapters:
        for m in cap.finditer(chunk):
            fig_no += 1
            maps[tag].setdefault(m.group(2), []).append(fig_no)
    out, used_by = [], {"A": {}, "B": {}, "S": {}}
    for tag, chunk in chapters:
        used = used_by[tag]
        def caption(m, tag=tag, used=used):
            key = m.group(2)
            i = used.get(key, 0)
            used[key] = i + 1
            return m.group(1) + str(maps[tag][key][min(i, len(maps[tag][key]) - 1)])
        chunk = cap.sub(caption, chunk)
        # prose references ("Figure 16 shows") to a figure of the same part
        chunk = re.sub(r"(?<![*>] )\bFigure (\d+)\b(?! –)",
                       lambda m, tag=tag: "Figure %d" % maps[tag][m.group(1)][0]
                       if m.group(1) in maps[tag] else m.group(0), chunk)
        out.append(chunk)

    out.append(CONCLUSION.format(n=n + 1))
    OUT.write_text(COVER + "\n" + INTRO + "\n" + "\n".join(out), encoding="utf-8")
    print("chapters:", [c.splitlines()[0] for c in out])
    print("figures:", fig_no, "->", OUT.name)


if __name__ == "__main__":
    main()
