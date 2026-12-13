"""Builds the player guide, doc/Deep-Salvage-How-to-Play.pdf.

The text and numbers are written by hand: when src/shared/Config changes, update them here and
run this again.

    pip install reportlab
    python tools/make_guide.py
"""

import os

from reportlab.lib.colors import HexColor, white
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.platypus import CondPageBreak, PageBreak, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "doc", "Deep-Salvage-How-to-Play.pdf")

NAVY, BLUE, PALE, LINE, GREY = (HexColor(c) for c in ("#0B3954", "#1B6CA8", "#E6F1F8", "#A9C0D0", "#5B6770"))
WIDTH = 480  # of the text column, in points

body = ParagraphStyle("body", fontName="Helvetica", fontSize=10.5, leading=15, spaceAfter=6)
cell = ParagraphStyle("cell", parent=body, fontSize=9.5, leading=12.5, spaceAfter=0)
head = ParagraphStyle("head", parent=cell, fontName="Helvetica-Bold", textColor=white)
h1 = ParagraphStyle("h1", fontName="Helvetica", fontSize=18, leading=23, textColor=NAVY, spaceBefore=14, spaceAfter=6)
h2 = ParagraphStyle("h2", fontName="Helvetica", fontSize=13, leading=17, textColor=BLUE, spaceBefore=8, spaceAfter=4)
bullet = ParagraphStyle("bullet", parent=body, leftIndent=14, bulletIndent=3, spaceAfter=3)
centre = ParagraphStyle("centre", parent=body, alignment=TA_CENTER)
tagline = ParagraphStyle("tagline", parent=centre, fontSize=12, leading=18, textColor=GREY)
title = ParagraphStyle("title", parent=centre, fontSize=30, leading=38, textColor=NAVY)

story = []


def add(text, style=body):
    story.append(Paragraph(text, style))


# `room` is how many points must be left on the page; more of it keeps a table in one piece.
def section(text, room=130):
    story.append(CondPageBreak(room))
    add(text, h1)


def sub(text, room=90):
    story.append(CondPageBreak(room))
    add(text, h2)


def bullets(*items):
    for item in items:
        story.append(Paragraph(item, bullet, bulletText="•"))


def table(widths, header, *rows):
    data = [[Paragraph(t, head) for t in header]] + [[Paragraph(t, cell) for t in row] for row in rows]
    t = Table(data, colWidths=[w * WIDTH for w in widths], repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), NAVY),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [white, PALE]),
        ("GRID", (0, 0), (-1, -1), 0.5, LINE),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
    ]))
    story.extend([t, Spacer(1, 8)])


def callout(text):
    t = Table([[Paragraph(text, ParagraphStyle("callout", parent=body, spaceAfter=0))]], colWidths=[WIDTH])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), PALE),
        ("BOX", (0, 0), (-1, -1), 1, BLUE),
        ("LEFTPADDING", (0, 0), (-1, -1), 9),
        ("TOPPADDING", (0, 0), (-1, -1), 6),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
    ]))
    story.extend([Spacer(1, 4), t, Spacer(1, 4)])


# --- cover ---------------------------------------------------------------------------------

story.append(Spacer(1, 120))
add("DEEP SALVAGE", title)
add("Player Guide: How to Play, Rules and Tips", tagline)
story.append(Spacer(1, 24))
add("Dive, loot, survive: can you make it back up?", tagline)
story.append(Spacer(1, 36))
add(
    "Plunge into a flooded harbor city, grab glowing relics, and get out before your air runs dry... "
    "or something down there finds you. Play alone or in a squad of up to 4 divers.",
    centre,
)
story.append(PageBreak())

# --- 1-3 -----------------------------------------------------------------------------------

section("1. The Goal")
add(
    "Dive into the sunken Harbor, collect as many valuable relics as you can, and get back to the surface "
    "alive. Sell them for Coins, spend the Coins on better gear, and go back for rarer treasure."
)
callout(
    "<b>The golden rule:</b> loot is only yours once you climb the yellow ladder out. If you die down there, "
    "you drop everything you were carrying. Your weapon, gear and backpack are safe."
)

section("2. How a Dive Works")
table(
    (0.17, 0.83),
    ("Step", "What to do"),
    ("1. Dive", "Press the DIVE button. You drop into the flooded shaft and your oxygen starts draining. Hold C to swim down."),
    ("2. Explore", "Swim through the sunken rooms. Turn your lamp on to see, and off to hide."),
    ("3. Loot", "Hold E to take a relic. Everything lying on the floor can be taken too, down to the seashells."),
    ("4. Extract", "Swim back and climb the yellow ladder out of the shaft to keep your loot."),
    ("5. Sell", "Open the gold counter, pick the relics you want to sell, and get Coins. Keep the rest."),
    ("6. Upgrade", "Spend your Coins at the SHOP building, then dive again."),
)

section("3. Controls")
table(
    (0.37, 0.25, 0.17, 0.21),
    ("Action", "Keyboard", "Gamepad", "Mobile"),
    ("Start a dive", "DIVE button", "DIVE button", "DIVE button"),
    ("Swim", "WASD + camera", "Left stick", "Thumbstick"),
    ("Swim up / down", "Space / C or Ctrl", "A / L2", "Up / Down buttons"),
    ("Take relic / use counter, shop, pedestal", "Hold E", "Hold X", "Tap prompt"),
    ("Attack (hold to keep swinging)", "Left click", "R2", "Attack button"),
    ("Stun gun (once you own it)", "Q", "L1", "Stun button"),
    ("Sprint (hold)", "Shift", "L3", "Sprint button"),
    ("Toggle lamp", "F", "Y", "Lamp button"),
    ("Ping for your squad", "G", "R1", "Ping button"),
    ("Drop heaviest relic", "X", "B", "Drop button"),
    ("Hide UI (for clips)", "H", "-", "-"),
)
add(
    "The SQUAD, ITEMS, BOOK and SHOP buttons are on the left of the screen. ITEMS shows your relics, lets you "
    "switch weapons, and lets you put on or take off what you wear."
)

# --- 4 -------------------------------------------------------------------------------------

section("4. The Rules")
sub("Oxygen")
bullets(
    "Your first tank lasts about 2 and a half minutes. The oxygen bar shows how much is left.",
    "Sprinting burns air 75% faster.",
    "Carrying heavy loot burns up to 25% more air.",
    "Below 25% air, your breathing gets louder. That's your cue to head back.",
    "If your oxygen hits zero, you're out.",
)
sub("Your backpack")
bullets(
    "You start with room for 10 items. Every item takes one space, whatever its size.",
    "Every relic also has a weight. The more weight you carry, the slower you swim: up to 40% slower.",
    "The same loot slows you down less in a bigger backpack.",
    "Press X to drop your heaviest relic. That can save your life in a chase.",
)
sub("Noise")
bullets(
    "Picking up or dropping a relic makes noise. Most big, heavy relics are louder.",
    "Sprinting, sonar pulses and prying open clams also make noise. Creatures nearby can hear it.",
)
sub("Getting hurt, downed and dying", 120)
bullets(
    "Creatures take away health when they hit you. At zero health, or zero air, you're out.",
    "If a squadmate is still diving, you are downed instead of dying. Your air pauses and you wait.",
    "A squadmate has 20 seconds to reach you and hold the prompt for 2 seconds to revive you. You come back "
    "with at least 30% air and at least half your health.",
    "If nobody revives you in time, or no squadmate was diving, you die.",
    "When you die, every relic you were carrying drops where you fell. Other divers can swim over and pick it up.",
)
sub("Extracting")
bullets(
    "Climb the yellow ladder out of the shaft. Everything in your backpack becomes yours.",
    "Leaving the game during a dive does not save what you were carrying.",
)

# --- 5 -------------------------------------------------------------------------------------

section("5. Creatures", 380)
add("Four kinds of creature live in the Harbor. Each one hunts differently, so each one needs a different plan.")
table(
    (0.15, 0.425, 0.425),
    ("Creature", "How it hunts", "How to survive"),
    (
        "The Stinger",
        "A small electric jellyfish. Weak and slow, but it stings if it reaches you.",
        "Swim away, or fight it. It's the best first fight, even with just a knife.",
    ),
    (
        "The Drifter",
        "A big jellyfish. Spots your lamp from far away, but only notices you in the dark when you're very close. "
        "Also investigates noises.",
        "Turn your lamp off (F) and slip away. With a light backpack you can outswim it. If you're loaded down, "
        "sprint, drop loot or go dark.",
    ),
    (
        "The Lurker",
        "An eel that hides in a wall vent and lunges at noise in its room. There's a short windup before each lunge.",
        "Don't sprint near vents, and be careful with loud relics. When it winds up, dodge sideways: it lunges at "
        "where the noise was, not where you are now.",
    ),
    (
        "The Warden",
        "A rare boss that may show up when someone carries a lot: a backpack 70% full, or 1,000 Coins worth of relics. "
        "Leaves after a while if nobody is carrying that much.",
        "An empty-handed diver outruns it. One weighed right down can't, at least with starter fins. Drop loot (X), or "
        "fight it together with strong weapons.",
    ),
)
add(
    "There is one Stinger and one Drifter in the Harbor at a time. Any creature you defeat drops a valuable trophy, "
    "and for the first 45 seconds only the diver who did the most damage can take it. The creature is back about a "
    "minute later (the Warden only when someone is carrying a lot again)."
)

# --- 6 -------------------------------------------------------------------------------------

section("6. Relics and Rarity")
add(
    "There are 66 different finds, in six rarities. Rarer ones are worth far more, look more special and "
    "glow from farther away. These are the relics that turn up in the rooms:"
)
table(
    (0.15, 0.17, 0.2, 0.48),
    ("Rarity", "How common", "Value (Coins)", "Examples"),
    ("Common", "Very common", "10 - 16", "Rusty Compass, Copper Coin, Waterlogged Boot"),
    ("Uncommon", "Common", "45 - 65", "Brass Bell, Silver Locket, Cannonball"),
    ("Rare", "Uncommon", "150 - 240", "Captain's Logbook, Gold Pocket Watch, Golden Conch"),
    ("Epic", "Rare", "420 - 700", "Clockwork Squid, Crystal Nautilus, Golden Tide Idol"),
    ("Legendary", "Very rare", "1,500 - 2,600", "Drowned Crown, Heart of the Harbor, Poseidon's Trident"),
    ("Mythic", "Almost never", "8,000 - 10,000", "Leviathan's Eye, Star of Atlantis"),
)
sub("Other treasure", 220)
table(
    (0.2, 0.55, 0.25),
    ("Find", "How to get it", "Value (Coins)"),
    (
        "Floor finds",
        "Shells, urns, anchors, treasure chests: if it's on the floor, you can take it. Once in a while a spot turns up "
        "something special, like the Siren Queen's Mask.",
        "2 - 2,400",
    ),
    (
        "Giant clam pearls",
        "Hold the prompt to pry a clam open, then grab the pearl within 4 seconds. If you're still close when it "
        "shuts, it hurts you. An emptied clam takes 4 minutes to grow a new pearl.",
        "380 - 9,000",
    ),
    ("Creature trophies", "Defeat a creature and take what it drops, like the Luminous Jelly Soul.", "340 - 5,000"),
)
add(
    "Relics and floor finds come back about 30 seconds after someone takes them, so a room is never empty for long. "
    "A chest or golden urn often comes back as something humbler."
)
sub("Mutations", 110)
add("About 1 in 50 relics in the rooms has a special mutation that multiplies its value:")
table(
    (0.25, 0.25, 0.25, 0.25),
    ("Barnacled", "Glowing", "Gilded", "Cursed"),
    ("x1.5 value", "x2 value", "x3 value", "x4 value"),
)

# --- 7 -------------------------------------------------------------------------------------

section("7. The Shop")
add(
    "Hold E at the SHOP building, or press the SHOP button (it appears after you make it out of your first dive). "
    "The shop is only open on the surface. Prices are in Coins. Weapons and backpacks may also show a Buy with Robux button: it unlocks exactly the same thing. Everything in this "
    "section is yours for good, even if you die."
)
sub("Gear (Power-Ups tab)")
table(
    (0.18, 0.42, 0.13, 0.13, 0.14),
    ("Gear", "What it improves", "Level 1", "Level 5", "First upgrade"),
    ("Oxygen Tank", "How long your air lasts", "about 2:35", "about 4:45", "250"),
    ("Fins", "Swim speed", "16", "22", "200"),
    ("Lamp", "How far your light reaches", "28", "60", "150"),
    ("Sonar", "Pulses every 5 seconds to reveal relics nearby, and makes a little noise", "40 range", "130 range", "400 to unlock"),
)
sub("Power-ups (Power-Ups tab)")
table(
    (0.18, 0.5, 0.32),
    ("Power-up", "What it does", "Price of each level"),
    ("Stun Gun", "Freezes a jellyfish for 10 seconds, other creatures for less. Recharges in 30, 25 or 20 seconds.", "1,500 / 4,000 / 10,000"),
    ("Swim Faster", "Swim 5%, 10% or 15% faster.", "1,000 / 3,500 / 9,000"),
    ("Armor Plating", "Take 15%, 30% or 45% less damage.", "1,200 / 4,000 / 11,000"),
    ("Second Wind", "Once per dive, running out of air refills 25% or 40% of your tank instead.", "2,500 / 7,000"),
)
sub("Backpacks (Power-Ups tab)")
table(
    (0.4, 0.3, 0.3),
    ("Backpack", "Holds", "Price"),
    ("Your first backpack", "10 items", "Free"),
    ("Satchel", "15 items", "400"),
    ("Salvage Pack", "25 items", "2,500"),
    ("Deep Hauler", "30 items", "3,500"),
    ("Leviathan Vault", "100 items", "60,000"),
)
sub("Weapons (Weapons tab)", 150)
add("Nobody starts with a weapon. Sell your first finds, then buy a knife.")
table(
    (0.28, 0.12, 0.42, 0.18),
    ("Weapon", "Damage", "Good to know", "Price"),
    ("Diver's Knife", "10", "Short and quick. Enough for a Stinger.", "300"),
    ("Salvager's Cutlass", "20", "Twice the damage of the knife", "900"),
    ("Coral Blade", "36", "Fast and sharp", "3,500"),
    ("Harpoon Gun", "60", "Hits from across a room, slow to reload", "7,500"),
    ("Tide Trident", "62", "Long reach", "14,000"),
    ("Abyssal Greatsword", "95", "The strongest weapon there is", "35,000"),
)
add(
    "The Style tab has lamp colors, trails, tails, wings and crowns. Extras may have game passes and Coin packs. "
    "Mermaid tails also make you swim 10% faster."
)

# --- 8-11 ----------------------------------------------------------------------------------

section("8. Daily Currents")
add("The Harbor rearranges itself every day, and each day has one special current that changes the rules:")
table(
    (0.33, 0.67),
    ("Current", "Effect"),
    ("Rich Currents", "Rare and better relics are twice as common."),
    ("Glowing Tide", "Mutations are three times as likely."),
    ("Calm Waters", "Your oxygen lasts about 15% longer."),
    ("Restless Deep", "Creatures hear you from 50% farther away."),
    ("Collector's Market", "Relics sell for 25% more."),
)

section("9. Playing With a Squad")
bullets(
    "Squads have up to 4 divers. Open the SQUAD button to invite players in your server, or use Invite Friends to "
    "bring friends into the game. Invites last 60 seconds.",
    "Press G to ping a spot: point out relics, danger or the way out. Pings last 6 seconds.",
    "Squadmates can revive you when you're downed, and recover the loot you dropped if you die.",
    "Split the work: one diver lights the way, one carries heavy loot, one brings the best weapon.",
)

section("10. Your Base and the Collection Book")
bullets(
    "There are five bases around the shaft, one for each player, with your name on the sign. Each has 10 display "
    "pedestals. Hold E on a pedestal to show off a relic, and again to take it back.",
    "Only you can put relics on your pedestals or take them off. Nobody can steal them.",
    "The BOOK button opens your Collection Book. It tracks every relic you've brought home.",
    "Book milestones pay once: find a mutated relic (450 Coins), discover half the Harbor relics (500 Coins), and "
    "discover all of them (2,000 Coins and the title Harbor Historian).",
)

section("11. Survival Tips")
bullets(
    "Head back while you still have enough air for the swim up, not just the swim down.",
    "Go dark near the Drifter. Your lamp is what it sees.",
    "Never sprint past a Lurker vent.",
    "When your backpack is full, one Legendary is worth more than everything Common in it. Drop junk to make room.",
    "If the Warden shows up, someone is carrying too much. Drop your heaviest relic and swim.",
    "An early Oxygen Tank, or the Satchel backpack, pays for itself fast.",
    "A light, quick run that makes it home beats a greedy run that doesn't.",
)
story.append(Spacer(1, 12))
add("<i>Good luck down there, diver.</i>", centre)


def footer(canvas, doc):
    if doc.page == 1:
        return
    canvas.setFont("Helvetica", 8.5)
    canvas.setFillColor(GREY)
    canvas.drawString(54, 34, "Deep Salvage - Player Guide")
    canvas.drawRightString(letter[0] - 54, 34, f"Page {doc.page}")


SimpleDocTemplate(
    OUT, pagesize=letter, leftMargin=60, rightMargin=60, topMargin=50, bottomMargin=56,
    title="Deep Salvage - Player Guide", author="Deep Salvage", invariant=1,
).build(story, onFirstPage=footer, onLaterPages=footer)
