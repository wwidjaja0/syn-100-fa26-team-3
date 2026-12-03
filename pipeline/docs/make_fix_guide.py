"""Printable fix guide: every problem in the cabin and the reef tank, and every way to fix it.

    python pipeline/docs/make_fix_guide.py        # -> docs/FIX_GUIDE.pdf (US Letter)

Needs reportlab. The numbers come from the game's scripts (named next to each section); if a
script's constants change, update the text here and rebuild.
"""
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import inch
from reportlab.platypus import (KeepTogether, Paragraph, SimpleDocTemplate, Spacer, Table,
                                TableStyle)

OUT = Path(__file__).resolve().parents[2] / "docs" / "FIX_GUIDE.pdf"

INK = colors.HexColor("#1b1416")
ACCENT = colors.HexColor("#a6461f")      # the game's rust orange, darkened for print
TEAL = colors.HexColor("#1e5066")
RULE = colors.HexColor("#b9aea4")
SHADE = colors.HexColor("#f1ece6")

ss = getSampleStyleSheet()
TITLE = ParagraphStyle("t", parent=ss["Title"], fontName="Helvetica-Bold", fontSize=24, leading=28,
                       textColor=INK, spaceAfter=4)
SUB = ParagraphStyle("s", parent=ss["Normal"], fontName="Helvetica", fontSize=10.5, leading=14,
                     textColor=colors.HexColor("#5a4f4a"), alignment=TA_CENTER, spaceAfter=14)
H1 = ParagraphStyle("h1", parent=ss["Heading1"], fontName="Helvetica-Bold", fontSize=14, leading=17,
                    textColor=ACCENT, spaceBefore=12, spaceAfter=5)
H2 = ParagraphStyle("h2", parent=ss["Heading2"], fontName="Helvetica-Bold", fontSize=11, leading=14,
                    textColor=TEAL, spaceBefore=8, spaceAfter=3)
BODY = ParagraphStyle("b", parent=ss["Normal"], fontName="Helvetica", fontSize=9.5, leading=12.5,
                      textColor=INK, spaceAfter=4)
CELL = ParagraphStyle("c", parent=BODY, fontSize=8.6, leading=10.8, spaceAfter=0)
CELLB = ParagraphStyle("cb", parent=CELL, fontName="Helvetica-Bold")
HEAD = ParagraphStyle("hd", parent=CELL, fontName="Helvetica-Bold", textColor=colors.white)
STEP = ParagraphStyle("st", parent=BODY, leftIndent=16, bulletIndent=2, spaceAfter=2.5)


def p(text, style=BODY):
    return Paragraph(text, style)


def table(head, rows, widths, bold_first=True):
    data = [[p(h, HEAD) for h in head]]
    for r in rows:
        data.append([p(c, CELLB if (i == 0 and bold_first) else CELL) for i, c in enumerate(r)])
    t = Table(data, colWidths=[w * inch for w in widths], repeatRows=1)
    style = [
        ("BACKGROUND", (0, 0), (-1, 0), TEAL),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("GRID", (0, 0), (-1, -1), 0.5, RULE),
        ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4),
        ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]
    for i in range(2, len(data), 2):
        style.append(("BACKGROUND", (0, i), (-1, i), SHADE))
    t.setStyle(TableStyle(style))
    return t


def steps(items):
    return [Paragraph(s, STEP, bulletText=f"{i}.") for i, s in enumerate(items, 1)]


def bullets(items):
    return [Paragraph(s, STEP, bulletText="•") for s in items]


def footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(colors.HexColor("#7a6f69"))
    canvas.drawString(0.6 * inch, 0.45 * inch, "Ouroboros' Cabin  -  Fix Guide (spoilers)")
    canvas.drawRightString(letter[0] - 0.6 * inch, 0.45 * inch, f"Page {doc.page}")
    canvas.setStrokeColor(RULE)
    canvas.line(0.6 * inch, 0.6 * inch, letter[0] - 0.6 * inch, 0.6 * inch)
    canvas.restoreState()


def build():
    s = []
    s.append(p("OUROBOROS' CABIN", TITLE))
    s.append(p("Fix guide: every problem in the cabin and the reef tank, and how to fix it. Spoilers.", SUB))

    # ------------------------------------------------------------ the short version
    s.append(p("The short version", H1))
    s.append(p("One order that works. Everything below explains each step, what else would work, and why.", BODY))
    s += steps([
        "<b>Plug the leak.</b> Click the sandbags under the window: the loose bag goes back over the hole. "
        "You can't end the day while water is running in.",
        "<b>Open the supply cabinet</b> and take what you need: air pump, sea lettuce, ice packs, bottles.",
        "<b>Fix the radio.</b> Take the battery from the charging dock and the PA speaker off the wall, open the "
        "radio's close-up and put each in its slot.",
        "<b>Put the pressure lantern out.</b> Click it once to look, then again to put it out (heat, source fix).",
        "<b>Turn the auto-feeder down.</b> On the tank's hood: click once to look, again to set it to once a day "
        "(oxygen, source fix).",
        "<b>Buy time while those work:</b> an ICE BOTTLE (ice pack + bottle) and a BATTERY AERATOR (air pump + "
        "airline tube, then + the spare battery) in the tank's slots. Plant the SEA LETTUCE in place of the dying kelp.",
        "<b>Report every fix over the radio</b> (click it when it shows a red !).",
        "<b>Keep the water right:</b> top off with PURE WATER, do water changes with SALTWATER (pure water + reef salt).",
        "<b>Pull the lamp's chain</b> to end the day. Fix the heat and the oxygen within <b>3 days</b> or the fish die.",
    ])

    # ------------------------------------------------------------ the cabin
    s.append(p("The cabin", H1))
    s.append(table(
        ["Problem", "How you know", "Fix", "Notes"],
        [
            ["Leak under the window",
             "Water runs in and pools on the floor; a red ! over the sandbags; the player points it out.",
             "Click the sandbags. The loose bag goes back over the hole and stays there.",
             "Blocks the night: you can't sleep while it leaks. Plug it first."],
            ["Broken radio",
             "Silent; its close-up shows two empty slots, SPEAKER and BATTERY.",
             "BATTERY from the charging dock (left of the power station) and the PA SPEAKER from the wall "
             "into the radio close-up's slots (drag, or hold and click).",
             "Using either part on the radio in the room opens the close-up. Fixed, it receives calls and "
             "sends your fix reports."],
            ["Heat through the shutters",
             "Opening the storm shutters lets the outside heat in; the screen's edges shimmer.",
             "Keep the shutters shut, except to collect rain water.",
             "Shut, the cabin is cooler and drier. The purifier only runs with them open."],
            ["Damp air cakes the salt",
             "Humidity (gauge above the bench) over half; the salt sack crusts with lumps.",
             "Keep the shutters shut in wet weather.",
             "Caked salt still works, it just takes up to 90 s to dissolve into saltwater."],
        ],
        [1.25, 1.8, 2.1, 2.15]))

    # ------------------------------------------------------------ the tank readings
    readings = [p("The reef tank's readings", H1)]
    readings.append(p("Click the tank (or the gauge board above it) for the close-up. The panel shows each reading, its "
               "safe band and three item slots; anything you put in a slot is used on the tank. Readings outside "
               "their band are orange. (scripts/tank/tank_panel.gd)", BODY))
    readings.append(table(
        ["Reading", "Safe band", "At the start", "What moves it", "Fix"],
        [
            ["Water temp", "24 - 29 C", "31.4 C (too hot)",
             "The cabin's heat (the lantern adds 3 C), the tank's lamp, open shutters.",
             "Lantern out (lasting). Ice bottle (quick, -1.5 C)."],
            ["Oxygen", "5 - 9 mg/L", "3.6 mg/L (too low)",
             "Warm water holds less. Rotting leftover food and dying kelp use it up.",
             "Feeder down (lasting). Battery aerator (quick). Sea lettuce. A water change gives a short bump."],
            ["pH", "8.0 - 8.3", "7.74 (too acidic)",
             "The cabin's CO2-heavy air dissolves in as the water turns over.",
             "SALTWATER water changes (pH 8.2 water). Sea lettuce lifts it while it grows."],
            ["Salinity", "33 - 36 ppt", "35.1 ppt (OK)",
             "Evaporation leaves the salt behind, so it creeps up.",
             "Top off with PURE WATER (no salt)."],
            ["Water level", "92 - 100 %", "97 % (OK)",
             "Evaporation, 1 - 2 % a day; faster when warm and dry.",
             "Top off with PURE WATER. A full tank hands the water back."],
        ],
        [0.95, 0.85, 0.95, 2.4, 2.15]))
    s.append(KeepTogether(readings))

    # ------------------------------------------------------------ the reef fixes
    s.append(p("The reef's fixes", H1))
    s.append(p("Each of the reef's problems has a <b>quick fix</b> that works in this tank only and then fails, and "
               "a <b>source fix</b> that removes the cause, lasts, and carries over to the real ocean. "
               "(scripts/tank/reef_fixes.gd)", BODY))
    s.append(table(
        ["Fix", "Problem", "Type", "How to do it", "How long it lasts", "Radio answer"],
        [
            ["Put the lantern out", "Heat", "Source",
             "Click the pressure lantern on the crates by the tank: once to look at it, again to put it out. "
             "The pendant lamp already lights the room.",
             "For good. The cabin loses the lantern's 3 C (about 700 W, the heat of seven people).",
             "San Diego: nothing the next day, good news the day after."],
            ["Ice bottle", "Heat", "Quick",
             "Craft ICE PACK + BOTTLE, put it in a tank slot.",
             "Cools the water 1.5 C as it melts over about a third of a day, then the heat comes back. "
             "Two ice packs, no freezer.",
             "San Diego, next day: it won't scale."],
            ["Turn the feeder down", "Oxygen", "Source",
             "Click the auto-feeder on the tank's hood: once to look, again to set it to once a day.",
             "For good. The rotting leftovers clear over a day or two and the oxygen climbs back.",
             "London: nothing the next day, good news the day after."],
            ["Battery aerator", "Oxygen", "Quick",
             "Craft AIR PUMP + AIRLINE TUBE = AERATOR, then AERATOR + BATTERY (the spare in the dock) = "
             "BATTERY AERATOR. Put it in a tank slot. A plain aerator has no power.",
             "Bubbles get oxygen in 3x faster until the battery runs flat, after about a day.",
             "London, next day: it won't scale."],
            ["Sea lettuce", "Kelp dying, oxygen, pH", "Quick",
             "SEA LETTUCE from the cabinet in a tank slot. It replaces the cold-water kelp rotting at 31 C.",
             "Takes up CO2 (pH up) and nutrients while it grows; after 2 days it spores, falls apart and "
             "gives it all back.",
             "San Diego, next day: it won't scale."],
            ["Water change", "pH, oxygen, salinity", "Upkeep",
             "Craft PURE WATER + REEF SALT = SALTWATER, put it in a tank slot.",
             "20 L of old water out, new seawater in (35 ppt, pH 8.2, oxygen). The cabin's air pulls the pH "
             "back down as the water evaporates, so repeat it.",
             "-"],
            ["Top-off", "Water level, salinity", "Upkeep",
             "PURE WATER in a tank slot.",
             "Puts back what evaporated. Does nothing for pH. Not needed when full.",
             "-"],
        ],
        [1.05, 0.75, 0.55, 2.0, 1.85, 1.1]))

    s.append(p("Report each fix", H2))
    s += bullets([
        "Once the radio works, a red ! over it means a fix hasn't been reported. Click the radio to tell the "
        "other cabins.",
        "San Diego answers about the heat (lantern, ice, sea lettuce); London about the oxygen (feeder, aerator). "
        "A station only answers once its own call has come in, which also marks it in red on the map.",
        "Quick fixes: told off the next morning. Source fixes: silence the next day, good news the day after.",
        "When a quick fix fails in the tank (ice melted, battery flat, lettuce crashed), the player notices.",
    ])

    # ------------------------------------------------------------ the fish
    s.append(KeepTogether([
        p("The fish: 3 days", H1),
        p("Hot water and low oxygen wear the fish down (scripts/tank/fish_health.gd). Each problem is half of it:", BODY),
        table(
            ["Water", "What happens"],
            [
                ["Neither fixed (at worst)", "Stressed by the end of day 1, sick by the end of day 2, all four dead "
                 "by the end of day 3. A quick day costs as much as a slow one."],
                ["Heat fixed, oxygen not (or the other way)", "Half as fast: about 6 days."],
                ["Both in the safe band", "They stop getting worse and slowly recover. A dead fish stays dead."],
            ],
            [2.2, 5.1]),
        Spacer(1, 4),
        p("<b>Signs:</b> STRESSED: slower, paler, hanging at the surface. SICK: barely moving, tilted, sinking, washed "
          "out. DEAD: belly up at the surface, one at a time (the yellow tang first, the clownfish last). The tank "
          "panel's title row says FISH OK / STRESSED / SICK or how many have died, and the player remarks on it.", BODY),
        p("<b>To save them:</b> water temp at or under 29 C and oxygen at or over 5 mg/L. The lantern out and the "
          "feeder down get there for good; the ice bottle and the battery aerator get there sooner.", BODY),
    ]))

    # ------------------------------------------------------------ recipes and where things are
    s.append(p("Recipes", H1))
    s.append(p("At the workbench: two things on the cutting mat, the result appears on the right; click it to make "
               "it. Either order works. (scripts/crafting/crafting.gd)", BODY))
    s.append(table(
        ["Result", "From", "Used for"],
        [
            ["SALTWATER", "PURE WATER + REEF SALT", "Water changes: pH, oxygen, salinity."],
            ["AERATOR", "AIR PUMP + AIRLINE TUBE", "Half of the battery aerator (useless without power)."],
            ["BATTERY AERATOR", "AERATOR + BATTERY", "Oxygen, quick fix."],
            ["ICE BOTTLE", "ICE PACK + BOTTLE", "Heat, quick fix."],
        ],
        [1.6, 2.4, 3.3]))

    s.append(p("Where everything is", H1))
    s.append(table(
        ["Item", "Where", "How you get it"],
        [
            ["BATTERY (x2)", "The charging dock on a crate, left of the power station.",
             "Click it. One for the radio, the spare for the aerator. The dock's light blinks while they "
             "charge, steady green when full."],
            ["PA SPEAKER", "On the wall, the speaker corner (right).", "Click it; the player looks, then takes it."],
            ["AIR PUMP, SEA LETTUCE, ICE PACK x2, BOTTLE x2", "The supply cabinet.",
             "Click the cabinet, then a shelf slot. Put things back by using them on the cabinet."],
            ["AIRLINE TUBE", "Hanging on the tank stand's door (far left).", "Click it."],
            ["PURE WATER", "The jerrycan under the UV purifier, below the window.",
             "The purifier runs while the shutters are open and it rains; click the jerrycan once it's full. "
             "It goes back under the purifier after you pour it."],
            ["REEF SALT", "The open sack right of the supply cabinet.",
             "Click it for one scoop at a time (one out at once). Caked in damp air."],
        ],
        [1.75, 2.35, 3.2]))

    s.append(p("Ending the day", H1))
    s += bullets([
        "Pull the hanging lamp's chain: lights out, the night passes, a new day and new weather.",
        "Not while the leak is open. Overnight the tank keeps changing (it evaporates, the fixes keep working "
        "or keep failing, the fish keep counting).",
        "Radio answers to your reports come in the morning.",
    ])

    s.append(p("The map", H1))
    s += bullets([
        "The microfiche reader on the wall, left of the bench. The other research cabins are marked in grey.",
        "When San Diego (the heat) and London (the oxygen) call you, they get a red blip and their area is "
        "printed; hover a mark to read that station's problems, click to zoom into its area.",
    ])

    doc = SimpleDocTemplate(str(OUT), pagesize=letter, leftMargin=0.6 * inch, rightMargin=0.6 * inch,
                            topMargin=0.6 * inch, bottomMargin=0.8 * inch,
                            title="Ouroboros' Cabin - Fix Guide", author="SYN100 Team 3")
    doc.build(s, onFirstPage=footer, onLaterPages=footer)
    print(OUT)


if __name__ == "__main__":
    build()
