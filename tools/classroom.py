"""Make the printed companion directly from the current game's log and station palette."""
import argparse
from io import BytesIO
import json
from pathlib import Path
import re

from fontTools.ttLib import TTFont as VariableFont
from fontTools.varLib.instancer import instantiateVariableFont
from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import letter
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
PDF = ROOT / "output/pdf/Tidewatch-classroom.pdf"
WIDTH, HEIGHT = letter
LOG = json.loads((GAME / "content/season.json").read_text())["log"]
TEST = json.loads((ROOT / "tests/weather.json").read_text())["streams"]["s4"]
MATCHES = [(i+1, r[2]) for i, r in enumerate(LOG) if r[:2] == ["gusty", "dark"]]
assert len(LOG) == 30 and len(MATCHES) == 10 and sum(a == "storm" for _, a in MATCHES) == 7
assert len(TEST) == 100 and sum(a[2] == a[3] for a in TEST) == 70 and sum(a[2] == "clear" for a in TEST) == 54
assert [sum(a[2] == "storm" for a in TEST if a[4:6] == group) for group in [[7, 10], [2, 2]]] == [28, 6]
INK = (GAME / "ui/ink.gd").read_text()
SEATS = re.findall(r'Color\("([\da-f]{6})"\)', INK.split("const SEATS := [")[1].split("]")[0])
KEYS = re.findall("KEY_([A-Z0-9]+)", (GAME / "app/stations.gd").read_text().split("const DEFAULT_KEYS := [")[1].split("]")[0])
assert len(KEYS) == len(SEATS) == 10
NAVY, TEAL, STEEL, LINE = "082944", "006f75", "375468", "8ca9b8"
ICE, WARM, GOLD, CORAL, WHITE = "e3f6f4", "fff5d8", "ffcc51", "be472f", "ffffff"
BOLD, BODY, DISPLAY = "DeckBold", "DeckMedium", "Lilita"
output = BytesIO()
doc = Canvas(output, pagesize=letter, pageCompression=1, invariant=1)
doc.setTitle("Tidewatch Atoll | Weather crew classroom kit")
doc.setAuthor("The Static Sea")
doc.setSubject("Station cards, weather log, forecasts, teacher guide and independent transfer checks")


# Keep the original build timestamps of the two Nunito instances. By
# default fontTools rewrites head.modified on every save, changing both
# embedded font checksums even when the PDF pages have not changed.
# The TrueType clock counts seconds since 1904-01-01 UTC.
FONT_TIMES = {BOLD: 3880051629, BODY: 3880051630}


def fonts():
    for name, weight in [(BOLD, 875), (BODY, 590)]:
        f = VariableFont(GAME / "fonts/Nunito.ttf")
        instance = instantiateVariableFont(f, {"wght": weight}, inplace=True)
        instance.recalcTimestamp = False
        instance["head"].modified = FONT_TIMES[name]
        for record in instance["name"].names:
            if record.nameID in (1, 4, 6):
                record.string = name.encode(record.getEncoding())
        raw = BytesIO()
        instance.save(raw)
        raw.seek(0)
        pdfmetrics.registerFont(TTFont(name, raw))
    pdfmetrics.registerFont(TTFont(DISPLAY, str(GAME / "fonts/LilitaOne.ttf")))


def fill(color):
    doc.setFillColor(HexColor("#" + color))


def stroke(color, width=1):
    doc.setStrokeColor(HexColor("#" + color))
    doc.setLineWidth(width)


def rule(x1, y1, x2, y2, color=LINE, width=.8):
    stroke(color, width)
    doc.line(x1, HEIGHT - y1, x2, HEIGHT - y2)


def box(x, y, w, h, color=WHITE, edge=None, radius=9, weight=.8):
    fill(color)
    if edge:
        stroke(edge, weight)
    doc.roundRect(x, HEIGHT-y-h, w, h, radius, fill=1, stroke=int(bool(edge)))


def disc(x, y, radius, color, edge=None, weight=1):
    fill(color)
    if edge:
        stroke(edge, weight)
    doc.circle(x, HEIGHT - y, radius, fill=1, stroke=int(bool(edge)))


def text(x, y, copy, font=BODY, pt=12, color=NAVY, align="left", maxw=None):
    copy = str(copy)
    extent = pdfmetrics.stringWidth(copy, font, pt)
    start = x - extent * {"left": 0, "mid": .5, "right": 1}[align]
    if maxw and extent > maxw + .01:
        raise ValueError(f"Too wide {extent:.1f}/{maxw} {copy}")
    assert 22 < start and start + extent < WIDTH-22 and 20 < y < HEIGHT-18, (x, y, copy)
    doc.setFont(font, pt)
    fill(color)
    doc.drawString(start, HEIGHT-y, copy)


def pixel(x, y, scale=1):
    doc.saveState()
    doc.translate(x, HEIGHT-y)
    doc.scale(scale, scale)
    stroke(NAVY, 2.3)
    doc.circle(0, 15, 3.8)
    for side in (-1, 1):
        fill(GOLD)
        doc.circle(side*14.5, -1, 4.1, stroke=1, fill=1)
    fill("67e5eb")
    doc.roundRect(-14, -12, 28, 23, 6, stroke=1, fill=1)
    fill(GOLD)
    doc.roundRect(-15, 6, 30, 9, 4, stroke=1, fill=1)
    fill(NAVY)
    for side in (-1, 1):
        doc.ellipse(side*6-1.45, -3, side*6+1.45, 2, fill=1, stroke=0)
    stroke(NAVY, 1.7)
    doc.bezier(-2.6, -4, -1.6, -6.9, 1.6, -6.9, 2.6, -4)
    doc.restoreState()


def top(part, heading, lead, page):
    doc.setLineCap(1)
    text(38, 41, "TIDEWATCH ATOLL", DISPLAY, 13, TEAL)
    text(173, 41, "/", BOLD, 12, STEEL)
    text(190, 41, part.upper(), BOLD, 10, STEEL)
    text(38, 79, heading, DISPLAY, 33, maxw=473)
    pixel(546, 62, 1.32)
    text(38, 106, lead, BODY, 12.3, maxw=536)
    rule(38, 121, 574, 121, NAVY, 1.75)
    rule(38, 741, 574, 741)
    text(38, 760, "THE STATIC SEA", DISPLAY, 10, TEAL)
    text(574, 760, f"WEATHER CREW    /    {page} OF 10", BOLD, 9, STEEL, "right")


def step(y, number, title):
    disc(50, y-5.5, 12, TEAL)
    text(50, y-.9, number, DISPLAY, 14, WHITE, "mid")
    text(72, y, title, BOLD, 15.5, maxw=502)


def write(y, prompt, x=38, end=574, pt=12):
    text(x, y, prompt, BODY, pt)
    start = x + pdfmetrics.stringWidth(prompt, BODY, pt) + 7
    assert start < end-29
    rule(start, y+3, end, y+3, STEEL, .75)


def grid(top_y, cols, rows, rh=30):
    box(38, top_y, 536, rh*len(rows), WHITE, LINE, radius=6)
    box(38, top_y, 536, rh, ICE, LINE, radius=5)
    for j, row in enumerate(rows):
        x = 38
        assert sum(cols) == 536
        for i, (content, w) in enumerate(zip(row, cols)):
            if i:
                rule(x, top_y, x, top_y+rh*len(rows))
            if content:
                text(x+w/2, top_y+(j+.5)*rh+4, content, BOLD if not i or not j else BODY,
                     11.4, NAVY, "mid", w-7)
            x += w
        if j:
            rule(38, top_y+j*rh, 574, top_y+j*rh)


def stations():
    top("Setup  /  Cut along the outlines", "One button each", "Deal the cards in seat order. Each player presses a different button to join.", 1)
    for i, (chip, key_name) in enumerate(zip(SEATS, KEYS)):
        x = 38 + 273*(i % 2)
        y = 137 + 104*(i // 2)
        doc.setDash(3, 3)
        box(x, y, 263, 94, WHITE, STEEL, 8, .8)
        doc.setDash()
        disc(x+47, y+47, 31.5, chip, NAVY, 1.6)
        text(x+47, y+35, "SEAT", BOLD, 8.9, NAVY, "mid")
        text(x+47, y+63.5, i+1, DISPLAY, 31.5, NAVY, "mid")
        text(x+91, y+26, "SUGGESTED KEY", BOLD, 10, TEAL)
        text(x+91, y+57, "Space" if key_name == "SPACE" else key_name, DISPLAY, 30)
        text(x+91, y+78, "My button", BODY, 10.4, STEEL)
        rule(x+151, y+79, x+245, y+79)
        pixel(x+226, y+33, .74)
    text(38, 680, "Before you sail", DISPLAY, 19)
    text(38, 701, "The letters are suggestions. Write a new key on the card if you change it.", BODY, 12.2)
    text(38, 720, "Choose Test together. Hold all buttons, check the count, then let go.", BOLD, 12.2, TEAL)
    doc.showPage()
def logbook():
    top("Marrow's Wharf  /  Player sheet", "Find both clues", "Today's wind is gusty. The sky is dark. Circle every day that has both clues.", 2)
    for i, (wind, sky, outcome) in enumerate(LOG):
        x = 38 + (i % 5)*108
        y = 136 + (i // 5)*61
        box(x, y, 104, 56, WHITE, LINE, 6)
        text(x+8, y+15, f"DAY {i+1}", BOLD, 9.4, STEEL)
        # Alternate row colours and icons would give away the task. Each day
        # uses the same visual language; only the recorded facts differ.
        text(x+52, y+32, f"{wind.title()}  /  {sky.title()}", BOLD, 11.1, NAVY, "mid", 98)
        text(x+52, y+47, outcome.title(), BODY, 11, TEAL, "mid")
    step(532, 1, "Count only the circled days.")
    write(562, "Matches", 38, 193)
    write(562, "Storms", 225, 378)
    write(562, "Clear days", 406, 574)
    text(38, 587, "Check your work. Storms plus clear days should equal all your matches.", BODY, 11.4, STEEL)
    step(624, 2, "Make a forecast before the next delivery.")
    text(38, 655, "Circle one", BOLD)
    for x, title in [(128, "Storm"), (236, "Clear sky"), (361, "Too close to call")]:
        disc(x, 651, 5.6, WHITE, NAVY, 1)
        text(x+13, 655, title)
    write(689, "I chose that because")
    write(720, "One thing that could still happen is")
    doc.showPage()


def compare():
    top("Trade Wind Strait  /  Player sheet", "Would you risk the oil?", "Record a plan before Delivery 1. Then find out what the sea has in store.", 3)
    step(151, 1, "Choose a load in ordinary weather.")
    grid(167, [170, 183, 183], [
        ["Crates on deck", "If Pixel is right", "If Pixel is wrong"],
        ["1 crate", "Gain 1 drop", "Lose nothing"],
        ["2 crates", "Gain 2 drops", "Lose 2 drops"],
        ["3 crates", "Gain 3 drops", "Lose 6 drops"],
    ], 27)
    write(301, "Number of crates", 38, 226)
    write(301, "My reason", 250, 574)
    write(334, "The actual weather was", 38, 298)
    write(334, "My oil change", 318, 574)
    write(364, "Would you pick the same load next time? Why?")
    step(405, 2, "Check both forecasters on the same 100 new days.")
    text(38, 431, "Before watching, circle the one you think will be right more often.", BODY, 11.9)
    grid(447, [168, 187, 181], [
        ["Forecaster", "Right out of 100", "Wrong out of 100"],
        ["Pixel", "", ""],
        ["GLOSS", "", ""],
    ], 32)
    box(38, 561, 536, 59, ICE)
    text(53, 583, "Look again at the days with a 7 out of 10 forecast.", BOLD, 12.4, TEAL)
    write(607, "Out of 40 new days like these, there were", 53, 390, 11.9)
    text(397, 607, "storms.", BODY, 11.9)
    step(657, 3, "GLOSS says, “One miss proves Pixel is broken.”")
    write(689, "What would you tell GLOSS?")
    rule(38, 721, 574, 721, STEEL)
    doc.showPage()


def sail():
    top("Free sail  /  Player sheet", "Run a new experiment", "Pick a buoy by reading its wind and sky. Keep your prediction secret until everyone is ready.", 4)
    step(153, 1, "Write down the two clues you are looking for.")
    write(185, "Wind", 38, 275)
    write(185, "Sky", 309, 574)
    grid(206, [60, 84, 98, 84, 111, 99], [
        ["Stop", "Buoy", "Wind", "Sky", "Both match?", "Result"],
        ["1", "", "", "", "Yes  /  No", ""],
        ["2", "", "", "", "Yes  /  No", ""],
        ["3", "", "", "", "Yes  /  No", ""],
        ["4", "", "", "", "Yes  /  No", ""],
    ], 37)
    text(38, 414, "Result means storm or clear. Circle Yes only when both clues match.", BODY, 11.4, STEEL)
    step(452, 2, "Count the matches and test your idea.")
    write(484, "Matching storms", 38, 245)
    write(484, "Matching clear days", 286, 574)
    text(38, 514, "My prediction", BOLD)
    for x, label in [(158, "More storms"), (298, "More clear days"), (466, "No leader")]:
        disc(x, 510, 5.6, WHITE, NAVY, 1)
        text(x+13, 514, label)
    text(38, 539, "Choose No leader for a tie or no examples. Test days are separate from your log.", BODY, 11.4, STEEL)
    write(571, "Before", 38, 173)
    text(180, 571, "right out of 20")
    write(571, "After", 319, 455)
    text(462, 571, "right out of 20")
    write(602, "What happened when you used both clues?")
    step(643, 3, "Try the idea somewhere new.")
    text(38, 669, "A book app asks five readers with tastes like yours. Three loved a story.", BODY, 12.1)
    write(695, "Would you try the story? Explain.")
    write(721, "Why could the app still be wrong?")
    doc.showPage()


def notes(y, lines):
    for i, line in enumerate(lines):
        text(38, y+18*i, line, BODY, 11.75, NAVY, maxw=535)


def key():
    top("Teacher  /  Keep this page", "Listen for the evidence", "Print page 1 once. Hand out pages 2 and 3 for the voyage, or page 4 for a short Free sail.", 5)
    step(151, 1, "Both clues matter  /  Page 2")
    storms = ", ".join(str(d) for d, s in MATCHES if s == "storm")
    clear = ", ".join(str(d) for d, s in MATCHES if s == "clear")
    notes(178, [
        f"Storms on days {storms}. Clear skies on days {clear}.",
        "The ten matching days are the group to count. Seven storms make storm the better guess.",
        "Ask for an example that went the other way. Day 2 is one. All 30 days would answer a",
        "different question because the wind and sky change.",
    ])
    step(271, 2, "Forecast and risk are two decisions  /  Page 3")
    notes(299, [
        "On Delivery 1, Pixel calls storm and a storm arrives. The three loads gain 1, 2 or 3 drops.",
        "Accept different loads if a player can explain the risk of losing oil. In a crew, check the",
        "individual receipt before looking at the shared tank. These payoffs apply outside fog.",
        "On the same 100 test days, Pixel has 70 right and 30 wrong. GLOSS has 54 right and",
        "46 wrong. Of the 40 days in the 7 out of 10 group, 28 have storms and 12 are clear.",
        "One miss can happen even when a forecast is useful. Ask which group each number describes.",
    ])
    step(428, 3, "Small samples can mislead  /  Page 4")
    notes(456, [
        "On the first round, count only matching buoys. A tie or zero matches means No leader.",
        "Before and After use the same 20 test days. Scores can stay flat or get worse. If there",
        "are no exact matches, Pixel still tries a sky-only forecast. Replay with a different route.",
        "For the book, 3 of 5 readers liked it. Two did not. A reader can reasonably try the story",
        "or skip it. Ask which part of the prediction they trust, and what else they want to know.",
    ])
    box(38, 564, 536, 159, WARM)
    text(54, 591, "What to look for at the end", DISPLAY, 20)
    text(54, 613, "Write I for independent, P for prompted or T for still to try.", BODY, 11.9, STEEL)
    for i, note in enumerate([
        "Uses both weather clues and names the group being counted.",
        "Explains why a forecast can miss, using a specific day.",
        "Separates the likely weather from how much oil to risk.",
        "Uses the idea in a new situation, such as the book suggestion.",
    ]):
        y = 639+i*22
        box(55, y-10, 12, 12, WHITE, TEAL, 2, 1)
        text(78, y, note, BOLD, 11.6, maxw=475)
    doc.showPage()


# Three comparable prompts per island, outside the weather and lantern story.
# The same task is read on separate occasions. No printed answer on a pupil strip.
ISLANDS = ("Wind Gap", "Twin Beacons", "Sun Shoal", "Ice Reach")
PROBES = {
    "A": [
        ("Mina wants a red kite on a short string. Here are the flight logs.",
         "Red, short   3 of 4 flew.     Red, long   1 of 5.     Blue, short   0 of 3.",
         "Did most kites like hers fly? How many trials belong in your count?"),
        ("A marble goes back into the bag after each draw. Each one is equally likely.",
         "The bag holds 7 green marbles and 3 blue ones. Take 10 draws.",
         "About how many green draws do you expect? Could the first draw be blue?"),
        ("Two teams try the same bottle flip under the same conditions.",
         "Team A lands 2 of 2 flips. Team B lands 15 of 20 flips.",
         "Which team has more evidence for a typical flip? What could fool us?"),
        ("A club timed its little cart on a wooden track and a plastic track.",
         "Now the track is covered in felt. The cart and the slope are the same.",
         "What information is missing? Describe a test before guessing its speed."),
    ],
    "B": [
        ("Leo wants to play a short puzzle with a friend. Read these player reviews.",
         "Short, pairs   1 of 4 liked it.     Short, solo   6 of 6.     Long, pairs   3 of 3.",
         "Did most players like Leo enjoy it? How many reviews should you use?"),
        ("A spinner has 10 equal parts. Each spin starts fresh.",
         "Six parts are yellow and four are purple. Spin it 10 times.",
         "About how many yellow stops do you expect? Could it land on purple first?"),
        ("Two teams toss the same beanbag into the same basket from the same spot.",
         "Team A scores on 12 of 16 tosses. Team B scores on 3 of 3 tosses.",
         "Who has more evidence for the usual result? What could fool us?"),
        ("A class tested a little paper boat in still water and in gentle waves.",
         "This time the waves are tall. The water depth and the boat are the same.",
         "What information is missing? How would you test how long it floats?"),
    ],
    "C": [
        ("Ari is looking for a quiet table on the top floor of a library at noon.",
         "Top, noon   4 of 5 quiet.     Top, evening   1 of 6.     Ground, noon   0 of 3.",
         "Was it usually quiet there at noon? How many visits should you count?"),
        ("Choose a card at random, put it back and shuffle before each new draw.",
         "There are 8 star cards and 2 moon cards. Take 10 draws.",
         "About how many stars do you expect? Could you draw a moon first?"),
        ("Two groups roll the same ball toward the same cup from the same distance.",
         "Group A gets 3 of 3 in the cup. Group B gets 18 of 24 in the cup.",
         "Who has more evidence for a typical roll? What could fool us?"),
        ("A playgroup tested how far a ball rolls on grass and on carpet.",
         "Now they have a tile floor. They use the same ball and the same ramp.",
         "What information is missing? Describe a test before predicting the distance."),
    ],
}


def radio_lesson():
    top("Teacher  /  Voice edition", "Take one island at a time",
        "Pick one idea for today. The four islands can be played in order or revisited separately.", 6)
    for i, (title, prompt, listen) in enumerate([
        ("Match both clues", "Which nights belong together?",
         "Listen for the same wind and sky, then a count of the matching nights."),
        ("Think in chances", "What could happen on the very next night?",
         "Listen for a likely total across many nights and a possible exception."),
        ("Check the sample", "Can a perfect little log fool us?",
         "Listen for how a few nights can look perfect by chance."),
        ("Find missing evidence", "What have we never seen?",
         "Listen for the missing type of wind and a plan to collect similar nights."),
    ]):
        y = 138+i*76
        box(38, y, 536, 68, ICE if i % 2 == 0 else WARM)
        disc(64, y+22, 13, TEAL)
        text(64, y+27, i+1, DISPLAY, 15, WHITE, "mid")
        text(88, y+22, ISLANDS[i]+"   /   "+title, BOLD, 13.7, maxw=462)
        text(88, y+41, prompt, BOLD, 11.5, TEAL, maxw=462)
        text(88, y+57, listen, BODY, 11, maxw=463)
    step(469, 1, "Set the seats before you speak.")
    notes(495, [
        "Choose an island, a group and the number of seats. Use Guest for a practice run.",
        "Use English throughout. An adult selects “Start voice” for speech or “Type” for text.",
        "Seat numbers rotate on screen. One shared microphone cannot identify a speaker.",
    ])
    step(568, 2, "Give everyone thinking time.")
    notes(594, [
        "Ask all players to decide quietly before the named player speaks on green. Try “hint”,",
        "“repeat”, “I’m not sure” or “pause”. Choose “Mic off” before a private conversation.",
        "After two trips, ask one player what changed and a different player what that means.",
    ])
    step(666, 3, "Check again away from the screen.")
    notes(692, [
        "After three trips, listen for a decision and a reason on a new card. Accept a fresh try.",
        "Use pages 7 to 9 for a separate check. Keep page 10 with the teacher. Save no names.",
    ])
    doc.showPage()


def slips(form):
    page = 7 + "ABC".index(form)
    top("Student  /  Cut apart", "Away from the sea    /    "+form,
        "Use just the strip for today’s island. Decide on your own. Explain your thinking.", page)
    for i, lines in enumerate(PROBES[form]):
        y = 135+i*151
        doc.setDash(3, 3)
        box(38, y, 536, 141, WHITE, STEEL, 8, .8)
        doc.setDash()
        box(48, y+8, 111, 21, TEAL, radius=6)
        text(103.5, y+22.5, f"ISLAND  {i+1}     /     {form}", BOLD, 10.5, WHITE, "mid")
        text(170, y+22, ISLANDS[i], BOLD, 12.4, TEAL)
        write(y+22, "Seat", 400, 462, 10.7)
        write(y+22, "Date", 476, 560, 10.7)
        for j, line in enumerate(lines):
            text(52, y+46+18*j, line, BOLD if j == 2 else BODY, 11.5, maxw=506)
        write(y+103, "My answer", 52, 558, 11.2)
        write(y+125, "My reason", 52, 558, 11.2)
    doc.showPage()


def observer():
    top("Teacher  /  One sheet per island", "Did the idea travel?",
        "Hand out one strip per student at a time. Ask for a decision and a reason in private.", 10)
    write(148, "Island", 38, 194)
    write(148, "Group", 203, 315)
    write(148, "Dates", 327, 574)
    notes(174, [
        "Use A before the lesson, B after it and C at least a day later. For even seats, swap A and B.",
        "Read aloud as needed. Collect all strips before discussing. Keep seating fixed across checks.",
    ])
    grid(207, [45, 78, 78, 78, 257],
         [["Seat", "Before", "After", "Later", "Example of thinking or next step"]]
         + [[str(i+1)] + [""] * 4 for i in range(10)], 22.1)
    text(38, 473, "Mark each check", BOLD, 12.5, TEAL)
    text(38, 493, "I   Right with a reason, alone      P   After help      R   Revisit      ?   Unclear or absent",
         BOLD, 11.7, maxw=535)
    text(38, 512, "For unclear speech, ask again or use the strip. Look for a change that lasts to the later check.",
         BODY, 11.25, STEEL, maxw=535)
    box(38, 529, 536, 199, WARM)
    text(52, 553, "Strip key    /    Accept words, counts or drawings", DISPLAY, 17.5, maxw=504)
    for i, (title, line) in enumerate([
        ("1    A   Yes, 3 of 4.       B   No, 1 of 4.       C   Yes, 4 of 5.",
         "Count only the trials that match both details. Leave the other two groups out."),
        ("2    A   About 7.       B   About 6.       C   About 8.",
         "Yes in all three. The other colour or shape is possible on the first try."),
        ("3    A   Team B, 20.       B   Team A, 16.       C   Group B, 24.",
         "More trials under the same conditions. A few perfect trials can happen by luck."),
        ("4    A   Felt.       B   Tall waves.       C   Tile.",
         "Repeat on the new surface or waves. Keep the other details alike. Measure again."),
    ]):
        text(52, 576+i*39.5, title, BOLD, 11.6, maxw=506)
        text(52, 592+i*39.5, line, BODY, 11.25, maxw=506)
    doc.showPage()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Rebuild in memory and compare the PDF without writing.")
    args = parser.parse_args()
    fonts()
    for page in (stations, logbook, compare, sail, key, radio_lesson):
        page()
    for form in PROBES:
        slips(form)
    observer()
    doc.save()
    content = output.getvalue()
    if args.check:
        if not PDF.is_file() or PDF.read_bytes() != content:
            raise SystemExit("The handout differs from a fresh build. Check the fonts, generator and package versions.")
        print("PASS: the printed handout matches a fresh build byte for byte.")
    else:
        PDF.parent.mkdir(exist_ok=True, parents=True)
        PDF.write_bytes(content)
        print(PDF)
