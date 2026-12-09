#!/usr/bin/env python3
"""生成界面效果图的英文提示词：页面内容（docs/08 第 3 节）× 画风方向（docs/08 第 4 节）。

用法：python3 tools/art/ui_prompts.py            # 写出 art/prompts/ui_page_<页>_<方向>.prompt.txt
页面内容和画风分开写，同一页换方向只换画风那一段，好比较。
"""
import os

HEAD = """A portrait 9:16 UI mockup of ONE finished screen from an original mobile game called "HordeBurst", a 2D horde-survivor where the hero recruits monsters into a personal army. It must look like a real screenshot of a polished, shipped, top-grossing mobile game: full-bleed, edge to edge, no phone frame, no annotations, no margins. The whole screen is painted in one go as a single coherent illustration.

ATTACHED IMAGES: {refs}

"""

TAIL = """

QUALITY BAR (most important): premium hand-painted mobile game UI. Every panel, card and button is a chunky physical object with visible thickness: a thick dark outline, a lit top bevel, a darker bottom lip, a soft drop shadow underneath, a small glossy highlight. Light comes from the top-left everywhere. Icons are small painted emblems with the same thick outline as the characters, never thin line icons. Rich but tidy: generous padding, aligned edges, consistent corner radius.
DO NOT make it flat: no flat single-color rectangles, no thin 1-pixel borders, no plain gradient boxes, no wireframe look, no generic app or website look, no stock casino look.
TEXT: all text is short English in one bold rounded sans-serif game font, large and perfectly legible, centered inside its button or plate, with a dark outline matching the panel. Spell the words exactly as given in quotes. No other text, no lorem ipsum, no tiny unreadable text.
AUDIENCE: teens and adults who like action games. Adventurous and punchy, not babyish: no pastel candy colors, no nursery look.
Do not reference or imitate any existing game, brand, logo or interface."""

REF_CHAR = "the hero sheet and the monster sheet are the FINAL character designs of this game; draw every character exactly as designed there (same shapes, colors and faces), small, as game sprites."
CAST = """CHARACTER FIDELITY (strict): only these characters may appear, each copied from the character sheets, never redesigned and never replaced by generic fantasy creatures (no goblins, no wolves, no dragons, no humans other than the hero).
- Hero "Lantern Mage": a small chibi child-like mage with a round cream face, big dark eyes and BROWN hair, a royal-blue hooded robe whose pointed hood tip flops backward, a bright ORANGE scarf and orange trim, a wooden staff with a curled top holding an orange gem, a glowing brass lantern in the other hand. No beard, no gray hair, no dark face.
- Mist Wisp: purple teardrop ghost with a flame-like tail on top, white eyes, two fangs. Mist Bat: small magenta bat with wide wings. Moss Beetle: teal dome-shelled beetle with green moss and two tiny mushrooms on its back. Spore Shroom: cream body under a red cap with white dots and a cannon hole on top. Sprout Folk: butter-YELLOW round body, closed happy eyes, one big green leaf on its head. Stone Golem: blue-gray boulder body with two huge shield-like stone forearms carved with a pale spiral, a moss patch on one shoulder, glowing orange eyes. Horn Charger: orange boar with ONE huge ivory horn. Mist Witch: mist-WHITE robe and tall crooked white hat, dark face with two cyan eyes, a staff topped with a yellow star (nothing purple on it). Shade Reaver: crimson creature with two long curved ivory blade claws and yellow eyes (no hood, no scythe)."""
REF_SCENE = "the battle illustration shows the final rendering style of the battlefield (thick-outline hand-painted cartoon, bright meadow, glowing spells); match it, but draw characters at the smaller size described below."
REF_LAYOUT = "the dark flat screenshot is the current placeholder build and is attached ONLY for layout: keep the same positions and proportions of the interface elements, but do NOT copy its flat look, its colors or its Chinese text; repaint every element in the art direction below."
REF_ANCHOR = "the finished UI mockup is the approved art direction for this game; this new screen must look like another screen of the very same game: identical panel material, button shapes, colors, font and icon style. Its characters are NOT reliable; take characters only from the two character sheets."

# ---------- 画风方向（docs/08 第 4 节）
STYLES = {
    'a': ("Lantern Night", """ART DIRECTION "LANTERN NIGHT": the interface is made of deep midnight-navy #1B2140 enamel slabs with a thick warm-gold #F2B632 beveled rim, a soft inner glow at the top and a dark navy lip at the bottom. Primary action buttons are molten lantern-orange #FF8A2B glossy pills with a bright yellow top highlight and a dark-orange underside. Secondary buttons are navy with a thin gold rim. "Watch a video" buttons are emerald green #2FBF71 pills with a small white play triangle. Cards are navy slabs whose rim and soft outer glow take the rarity color. Text is cream-white #FFF4D6 with a dark navy outline; important numbers are bright green #7CFF6B or gold. The warm lantern glow is the signature accent: small glints and embers around important things."""),
    'b': ("Ranger Camp", """ART DIRECTION "RANGER CAMP": the interface is built like a monster-tamer's field camp. Panels are carved warm wood planks #8A5A33 with darker end-grain edges, chunky thickness, brass rivets in the corners and bits of rope and leather strap. Card faces and info areas are cream parchment #F3E3C0 with slightly worn edges, pinned onto the wood. Titles sit on cloth banners with folded ribbon ends in lantern-orange #FF8A2B. Primary action buttons are big orange enamel plates set in a polished brass frame. Secondary buttons are small wooden tags. "Watch a video" buttons are green enamel plates #2FBF71 with a small white play triangle. RARITY MUST READ AT A GLANCE: each card's wooden frame is stained in its rarity color (gray-white, green, blue, purple or orange wood stain), a wax seal in the same color hangs on the card's corner, and rare-or-better cards have a soft glow of that color around the frame; the parchment inside stays cream. ONE PRIMARY COLOR RULE: orange enamel is reserved for the single most important button of a screen; every other button is a small carved wooden tag with cream text. The battle interface stays compact and low: thin wooden strips, no tall shelves, so the battlefield keeps most of the screen. Text is dark brown #3A2412 on parchment and cream #FFF4D6 with a dark-brown outline on wood and enamel; important numbers are forest green or gold."""),
    'c': ("Mist Stone", """ART DIRECTION "MIST STONE": the interface is carved from cool blue-gray stone #56607A, like ancient waystones of a misty forest. Panels are thick chiseled slabs with beveled edges, fine cracks, small tufts of green moss on some corners and inlaid rune lines that glow teal-cyan #4DE3D0. Primary action buttons are glowing amber crystal slabs #FFA53A set into a stone socket, lit from inside. Secondary buttons are small stone tablets with a teal glowing edge. "Watch a video" buttons are green crystal slabs #2FBF71 with a small white play triangle. Cards are upright stone tablets with a gem inlay and a glowing edge in the rarity color. Text is cream-white #FFF4D6 with a dark slate outline; important numbers are bright green or gold."""),
}

RAR = "Rarity colors used in this game: common = gray-white, good = green #5BD66B, rare = blue #4AA3FF, epic = purple #B06BFF, legendary = orange #FF9A2E."

# ---------- 页面内容（docs/08 第 3 节）
BATTLE_FIELD = """THE BATTLEFIELD (fills the whole screen behind the interface): Map 1 "Mistwood Meadow", bright soft green grass seen from a flat top-down 3/4 game camera, tiny pebbles and clover, thin white mist at the far edges. The camera is far away, so characters are SMALL: the hero is about 1/18 of the image height, common monsters are smaller than the hero.
- Hero: exactly one, the royal-blue Lantern Mage, at the horizontal center and 47% from the top, casting with the staff raised. A soft warm circle of lantern light with a thin pale-gold rim lies on the ground around the hero, radius about one third of the image width.
- The hero's army, 6 tamed monsters right around the hero, each standing on a glowing ring on the ground with 2 or 3 tiny gold stars over its head: two Stone Golems on blue rings in front, two purple Mist Wisps and one crimson Shade Reaver on green rings, one butter-yellow Sprout Folk on a green ring just behind the hero.
- The enemy horde: about 70 small monsters closing in from all sides, densest at the top and both sides: many purple Mist Wisps, magenta Mist Bats and teal Moss Beetles, a few red Spore Shrooms, orange Horn Chargers, white Mist Witches, blue-gray Stone Golems.
- Spells: three orange fireballs with flame trails flying outward, one pale-cyan ice burst freezing a few monsters, one jagged yellow lightning chain, a few floating white damage numbers with dark outlines ("132", "265", "88"), small green diamond gems and a few gold coins on the ground."""

PAGES = {
    'battle': ('battle', """THIS SCREEN: the in-game battle screen in the middle of a run, with the full heads-up interface on top of the battlefield. The battlefield must stay the star; the interface is compact and hugs the edges.

""" + BATTLE_FIELD + """

THE INTERFACE (on top; positions are percent of the image height from the top):
- 0 to 1%: a thin experience bar across the very top edge, about 60% filled, glowing.
- 2 to 7%: top bar. Far left: a small square PAUSE button (two vertical bars), next to it the text "Lv 14". Center: a large timer "08:12". Far right: "KILLS 4213". Directly under the timer, small: "BOSS 0:48".
- 9 to 13%, left side: a row of 6 small square skill slots; 5 are filled with painted skill emblems (a fireball, a snowflake, a lightning bolt, a shield, a green cross), each with a tiny level number in its corner; 1 is empty.
- On the left edge at 40% and on the right edge at 33%: two small orange arrow markers pointing off-screen with tiny labels "LAIR 31m" and "LAIR 44m".
- Right side, 58 to 66%: a round "BURST" button, fully charged and glowing with warm lantern light. Right side, 68 to 78%: a larger round "DASH" button with a ring-shaped cooldown gauge around it.
- 79 to 81%: one line of small text at the left "ARMY 6/8" and at the right a gold coin icon with "236".
- 82 to 86%: a row of four small equal buttons with clearly different looks: "REFRESH 5" and "TIER 2" are plain brown carved wooden tags with cream text (secondary, quiet); "GEAR 20" is the only orange enamel button of this screen (the player can afford it now); "PAIR 3" is the green video button with a white play triangle.
- 87 to 99%: the BEAST PEN: three recruit cards side by side, equal size. Each card shows a monster portrait on the left (card 1: Mist Witch, card 2: Stone Golem, card 3: Sprout Folk), and on the right the name ("Mist Witch", "Stone Golem", "Sprout Folk"), a small role emblem with one word ("RANGED", "TANK", "HEALER"), and a price line with stars and a coin: "2 stars  40". Card 2 has a small bright tag "MERGE!" on its top edge. Each card has a tiny index "1", "2", "3" in its corner."""),

    'skill': ('popup', """THIS SCREEN: the LEVEL-UP popup. The player just leveled up and picks one of three skill cards. The battle is paused behind it.

BACKGROUND: the same battlefield as in the game (bright meadow, the blue Lantern Mage in the center with a few tamed monsters, the horde around), but darkened to about 30% brightness and slightly blurred, with a big slow-turning burst of soft golden light rays behind the cards. The pause button, "Lv 6" and the timer of the top bar are barely visible through the dimming.

THE POPUP (positions are percent of the image height from the top):
- 5 to 7%: a small pill tag "LEVEL 6".
- 10 to 17%: the big title "LEVEL UP!" with sparkles, and under it one small line "Pick one".
- 21 to 75%: three wide horizontal skill cards stacked vertically with small gaps, each about 17% of the image height and 92% of the width. Every card has the same layout: a small round index badge on its top-left corner ("1", "2", "3"); on the left a big square icon frame holding the painted skill emblem with a glow in the rarity color; right of the icon: the rarity word in small caps, then the skill name in large letters colored by rarity, then one small line with the school and level, then one small line of description; on the far right a big green bonus number; in the top-right corner a small tag; in the bottom-right corner tiny gray text "OWNED".
  Card 1 (rare, blue rim): fireball emblem, "RARE", "Fireball", "Fire - Lv 1 > 2", "Hits harder", bonus "+25% DMG", tag "Lv 2".
  Card 2 (epic, purple rim, the fanciest card, with a soft purple glow): chain-lightning emblem, "EPIC", "Chain Bolt", "Storm - NEW", "Jumps between 4 foes", bonus "NEW SKILL", tag "NEW".
  Card 3 (common, gray-white rim): frost shard emblem, "COMMON", "Frost Nova", "Ice - Lv 2 > 3", "Wider freeze", bonus "+18% AREA", tag "Lv 3".
- 78 to 84%: two buttons side by side: left a secondary button "REFRESH  FREE 3", right a video button "BAN 3".
- 85 to 87%: one tiny line: "Refresh: new cards.  Ban: never offer a card again this run."
- 92 to 97%: a row labeled "SKILLS" with 6 small square slots; 4 are filled with small skill emblems (fireball, snowflake, lightning bolt, shield), 2 are empty.

""" + RAR),

    'gear': ('popup', """THIS SCREEN: the GEAR CHEST popup. The player spent gold to open a gear chest in the middle of a run and picks one of three trinkets. The battle is paused behind it.

BACKGROUND: the same battlefield as in the game (bright meadow, the blue Lantern Mage in the center with a few tamed monsters, the horde around), but darkened to about 30% brightness and slightly blurred, with a big slow-turning burst of soft golden light rays behind the cards. At 12% from the top, right behind the title, a small open treasure chest spilling warm light.

THE POPUP (positions are percent of the image height from the top):
- 5 to 7%: a small pill tag "CHEST 3".
- 10 to 17%: the big title "GEAR CHEST", and under it one small line "Pick one - next chest 31 gold".
- 21 to 75%: three wide horizontal gear cards stacked vertically with small gaps, each about 17% of the image height and 92% of the width. Every card has the same layout: a small round index badge on its top-left corner ("1", "2", "3"); on the left a big square icon frame holding the painted trinket with a glow in the rarity color; right of the icon: the rarity word in small caps, then the item name in large letters colored by rarity, then one small line with the slot, then one small line "New piece - takes 1 slot"; on the far right a big green bonus number; in the top-right corner a small tag "NEW"; in the bottom-right corner tiny gray text with the slot count.
  Card 1 (rare, blue rim): a gold ring with a glowing ember gem, "RARE", "Ember Ring", "Ring", bonus "+38% DMG", slot count "RINGS 1/2".
  Card 2 (common, gray-white rim): a round iron amulet on a cord, "COMMON", "Iron Amulet", "Amulet", bonus "+5% ARMOR", slot count "AMULETS 1/2".
  Card 3 (epic, purple rim, the fanciest card, with a soft purple glow): a small crystal lantern charm on a chain, "EPIC", "Swift Charm", "Lantern charm", bonus "+17% SPEED", slot count "CHARM 1/1".
- 78 to 84%: two video buttons side by side: "REFRESH 3" and "BAN 3".
- 85 to 87%: one tiny line: "Refresh: three new pieces.  Ban: never offer this stat again this run."
- 92 to 97%: a row labeled "GEAR" with 5 small square slots: two ring-shaped placeholders, two amulet-shaped placeholders, one lantern-charm placeholder; all empty with faint silhouettes.

""" + RAR),

    'home': ('home', """THIS SCREEN: the HOME screen (the "Battle" tab), where the player starts the next run. One clear main action: the big BATTLE button.

BACKGROUND: a calm, slightly dimmed painted view of a misty forest camp at dusk-blue hour, soft and low-contrast so the foreground pops: tree silhouettes, drifting mist, a few warm lantern lights far away. Not a flat color.

LAYOUT (positions are percent of the image height from the top):
- 2 to 7%: top bar. Left: a round avatar frame with the hero's face and a tiny level badge "12". Center: two resource pills, each with a small painted icon and a number: a glowing star-shaped stone "24" and a blue flame "1,380". Right: a round gear-shaped SETTINGS button.
- 9 to 14%: a title plate: small text "CHAPTER 1" and large text "Mistwood Meadow".
- 15 to 58%: the CHAPTER CARD, a large framed picture about 88% of the screen width: a painted bright vista of the first map (a sunny green meadow clearing in a misty forest with a broken stone lantern post, small monsters far away: purple Mist Wisps, magenta Mist Bats, a Stone Golem). A small left arrow button and a small right arrow button sit on the card's left and right edges. Along the card's bottom inside edge: a row of 5 small round boss medallions; the first 3 are lit and show a horned beast head, the last 2 are dark with a small lock. Under the row, small text "BEST 16:02".
- 50 to 73%: the HERO: the royal-blue Lantern Mage, large here (about 22% of the image height), standing in front of the bottom edge of the chapter card and overlapping it, holding the glowing lantern and the staff, a pool of warm light at the feet. On the hero's left a small tamed purple Mist Wisp with 3 tiny stars, on the right a small Stone Golem with 2 tiny stars, both friendly.
- 74 to 76%: one small line: "Bosses may drop: Hood, Star Stones".
- 77 to 87%: the big primary button "BATTLE", about 70% of the screen width, the brightest and most saturated object on the whole screen, with a soft glow.
- 90 to 100%: the bottom navigation bar with three tabs: "GEAR" (a helmet-and-staff emblem, with a small red notification dot), "BATTLE" (crossed staff and lantern emblem; this is the selected tab: raised, bigger and lit), "TALENTS" (a flame-in-a-ring emblem)."""),

    'equip': ('home', """THIS SCREEN: the GEAR screen (the "Gear" tab), where the player equips the hero and upgrades equipment with stars between runs.

BACKGROUND: the inside of a cozy adventurer's tent or workshop at night, soft and low-contrast so the foreground pops: hanging lanterns, shelves, a workbench, warm dim light. Not a flat color.

LAYOUT (positions are percent of the image height from the top):
- 2 to 7%: top bar. Left: a round avatar frame with the hero's face and a tiny level badge "12". Center: two resource pills, each with a small painted icon and a number: a glowing star-shaped stone "24" and a blue flame "1,380". Right: a round gear-shaped SETTINGS button.
- 9 to 54%: the PAPER-DOLL area. In the middle the HERO: the royal-blue Lantern Mage, large (about 30% of the image height), standing on a low round stone pedestal with a warm spotlight; the lantern and the top of the staff glow with a blue-white upgrade aura and tiny sparkles. On the left of the hero a column of 3 square equipment slots, on the right a column of 3 more. Each slot is a square frame whose border color is the item's rarity, holding a painted item icon, with a small plate in the bottom-right corner showing its star level. Left column from top: a blue hood (rare, blue border, "+7"), a robe (good, green border, "+3"), gloves (common, gray border, "+0"). Right column from top: boots (EMPTY slot: dark with a faint boot silhouette and a small plus sign), a brass lantern (epic, purple border, "+10", glowing), a wooden staff with an orange gem (legendary, orange border, "+12", glowing strongest).
- 55 to 61%: a stats strip with three big numbers and small painted icons: a sword "DMG 1,240", a heart "HP 860", a lantern ring "AURA 115%".
- 62 to 65%: one small line with a small set emblem: "Ember Set 2/3".
- 66 to 88%: the BAG: a small row of filter tabs ("ALL" selected, then tiny emblems of hood, robe, gloves, boots, lantern, staff), and under it a grid of item tiles, 4 columns by 2 rows. Each tile is a square with a rarity-colored border, an item icon and a star plate ("+2", "+5", "+0"...); one tile has a small "NEW" tag; the last 2 tiles are empty.
- 90 to 100%: the bottom navigation bar with three tabs: "GEAR" (a helmet-and-staff emblem; this is the selected tab: raised, bigger and lit), "BATTLE" (crossed staff and lantern emblem), "TALENTS" (a flame-in-a-ring emblem).

""" + RAR),
}

REFS = {
    'battle': "(1) " + REF_LAYOUT + " (2) " + REF_SCENE + " (3, 4) " + REF_CHAR,
    'popup': "(1) " + REF_LAYOUT + " (2, 3) " + REF_CHAR,
    'home': "(1, 2) " + REF_CHAR,
}

def build(page, style, anchor=False):
    kind, body = PAGES[page]
    refs = REFS[kind]
    if anchor: refs = "(1) " + REF_ANCHOR + " " + {'battle': "(2) " + REF_SCENE + " (3, 4) " + REF_CHAR, 'popup': "(2) " + REF_LAYOUT + " (3, 4) " + REF_CHAR, 'home': "(2, 3) " + REF_CHAR}[kind]
    return HEAD.format(refs=refs) + body + "\n\n" + CAST + "\n\n" + STYLES[style][1] + TAIL

if __name__ == '__main__':
    import sys
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'prompts')
    want = sys.argv[1:] or [p + ':' + s for p in PAGES for s in STYLES]
    for w in want:
        page, style = w.split(':')[:2]; anchor = w.endswith(':anchor')
        name = 'ui_page_%s_%s%s.prompt.txt' % (page, style, '_v2' if anchor else '')
        open(os.path.join(root, name), 'w').write(build(page, style, anchor) + "\n")
        print(name)
