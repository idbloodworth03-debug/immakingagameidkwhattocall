# Game Design

The working design for every system. Numbers are starting points for
balancing and live in `game/data/*.json`, so they can change without code.
Draft Duel's rules are in `game/data/draft_rules.json`, and the fighting
itself (speeds, timing, luck) in `game/data/battle_rules.json`.

## The big idea

An animal battler built around one mode, **Draft Duel**: a best-of-7 duel.
Each round you make 3 picks from your deck (new animals, more of the ones
you have, or stars for them), then watch your army fight on its own, an
all-out war of whole groups of animals. Every animal has a
class (Tank, Tank Destroyer, Ranged, Air or Specialist) that sets its row
and what it beats. First to 4 round wins takes the match.

The theme is wildlife rescue: chests are **cages** you open to **free**
animals, the player is a **Ranger**, and card rarity follows how endangered
the animal is in real life. You pick from a deck of 8 of the animals you free.

(Den Duel started as a real-time card battler with three dens per side and a
river across the field. That mode, "Classic battle", and the dens, river and
8-card deck were removed so Draft Duel is the whole game. Draft Duel has
its own deck of 8 now.)

## Draft Duel

The goal: a simple, clear game that feels like commanding an army. Armies
fight on their own, as armies: every card is a whole group of its animal,
and once the lines meet it's all-out war. Your choices are what to pick.
**Best of 7**: the first player
to win 4 rounds wins (at most 7 rounds; then the most wins, or a draw). The
score is always big at the top: "2 - 1", with 4 pips each.

**Each round: Pick, then Fight, then a quick result.**

**Pick 3.** Every round you make exactly 3 picks:
- **Round 1:** 3 starting animals from your deck of 8.
- **After that:** 4 animals from your deck, on a tray (rarer ones come up
  less often). Each pick is one of:
  - an offered animal you don't have yet: a **group** of it joins your
    army,
  - an offered animal you already have: it asks, with two big buttons,
    **Upgrade** (a star for every group of it) or **+N More** (another full
    group of it: "+6 More" for Squirrels, "+2 More" for Elephants),
  - tap an animal in your army (or its card in the row below) for the same
    two buttons. The computer chooses between them too.
- Stars go up to 3; each star after the first adds 60% health and bite.
- The army grows every round, up to 40 animals (`army_max_units`); after
  that more of an animal says "Army full" (upgrades still work).
- While you pick, your army stands in formation under the options; new
  groups march into their places.
- Tap your latest pick to take it back. **Fight!** lights up once all 3
  picks are made. Hold any card for its name and one short line.
- No money, no shop, no hearts: there are no Acorns any more.

**Groups** (`groups` in `game/data/classes.json`): every card brings a
group of its animal, sized by the animal's build: small animals come as a
bunch, big ones as a few.

| Build | How many | Who |
|---|---|---|
| Small | 6 | Gray Squirrel, Striped Skunk, Raccoon, King Cobra, Peregrine Falcon, Barn Owl, Hyacinth Macaw, Honey Badger, Red Fox, Red Panda, Sunda Pangolin, Electric Eel |
| Medium | 4 | Wolf Pack, Wild Boar, Komodo Dragon, Snapping Turtle, Harpy Eagle, California Condor, Harbor Seal, Pygmy Three-toed Sloth |
| Large | 3 | Lion, Tiger, Cerberus, Brown Bear, Giant Panda, Sumatran Orangutan, Wild Bactrian Camel, Unicorn, Mountain Gorilla |
| Huge | 2 | Asian Elephant, Black Rhino, Hippopotamus, Yeti, Dragon, Kraken |

The group shares what its class's squad carries (`squads`: as much as 1
Tank at 150% of the card's health and 130% of its bite, 2 Tank Destroyers
at 66%, 3 Ranged at 35% and 32%, 2 Air at 59%, 1 Specialist at 140% and
135%), equally: two Elephants have 75% of the card's health each, four
Turtles 37.5%. So a card is worth what it was whatever its group, and
`tune` in the same table nudges the cards a bigger or smaller group
changed the worth of (found with the power report). Each group carries a
banner in its team's color with its class's icon; a Mythic's animals are
heroes, with a gold ring.

**Classes** (`game/data/classes.json`): every animal has one, shown as an
icon on its card and on its group's banner. The army lines up in formation
by class (`formation`), one block across the field:

| Class | Place | What it does |
|---|---|---|
| Tank | The wall in front, shoulder to shoulder (a second line if it's long) | Tough: armored, everyone but Tank Destroyers does 30% less to it. Holds the front line |
| Tank Destroyer | The line behind the wall | +200% damage to Tanks (and no armor in the way); charges them after the clash; catches fliers that are down low (+50% damage to Air) |
| Ranged | The back ranks, every other line shifted half a place | Reaches at least 7 tiles; hits Air anywhere (+20% damage to it); fires in volleys |
| Air | Hovering over the Tank Destroyers | Flies: up high, only Ranged and Air can hit it. It comes down to strike an animal on the ground and stays low for 1.5 s after each strike, where Tank Destroyers can bite it. The Dragon is so big that whatever it strikes can hit back |
| Specialist | With its trait's rank, after that rank's own groups, so at its outer ends (Burrowers with the wall, the rest with the Tank Destroyers) | One trait: Burrow, Splash, Stun or Slow |

Each group stands together in its line: the first in the middle, the next
ones to its right and left in turn; a Mythic's heroes in the middle of
their rank's first line.

Counters: every class beats two and loses to two. Tank Destroyers beat
Tanks and Air (they catch a flier that has come down to strike), Ranged
beat Air, Tanks beat Ranged and Specialists, Air beats Tanks and
Specialists (they can't reach it), and Specialists beat Tank Destroyers
and Ranged.

**Low fliers** (`low_seconds`, `low_back` and `targets` in `classes.json`).
A flier is out of reach up high. To strike an animal on the ground it comes
down, and it stays low for 1.5 seconds after every such strike (you see it
drop). While it's low, a class whose `targets` is `ground_low` can hit it:
the Tank Destroyers. Tanks and Specialists (`ground`) can't; Ranged and
Air (`air_ground`) always can. So Air keeps the first strike, and a flier
that goes after Ranged or Tanks is safe from them, but not from the Tank
Destroyers next to them.

The biggest flier is the exception (`low_back`: the builds it holds for,
`["huge"]`, the Dragon): while a Dragon is low, the animal it last struck
can hit back, whatever its class. A Tank it burns swats it; the Tank next
to that one still can't.

Why both rules: until December 2026 nothing on the ground could ever hit
a flier. Armies of Air won 75% of their fights against the other classes
(the class report below), and in drafted matches the herd with more Air
won 74% of the rounds. The first was every flier; the second turned out to
be one card. A match's first rounds are small herds of each player's best
cards, mostly Tanks and Specialists, and a Dragon among them could be hit
by almost nothing: in rounds 1 to 3 the herd with more Air won 85%, and
from round 4 on, with bigger herds, about half. Letting every flier's prey
hit back fixed that but broke the small fliers (a group of six owls falls
to a Tank's swats; armies of Air won 12%), so only the Dragon's prey does.

Specialist traits: **Burrow** (lines up on the wall's flank, digs in as the
march starts, travels underground and pops up behind the enemy's last row),
**Splash** (every hit also hits the group around the target for 75%),
**Stun** (every second hit freezes the target for 1 second), **Slow** (hits
slow the target 50% for 2.5 seconds).

**Fight** (`scripts/battle/battle_army.gd`, numbers in `battle_rules.json`
"army"). The armies line up, each one block across the field, and fight on
their own, as armies:
1. **Lineup:** both armies stand in formation a moment, then FIGHT!
2. **March:** each army moves up as one, at one pace, every animal in its
   place and the whole army in step (with dust and a stomp on every step).
3. **Volleys:** Ranged ranks stop to shoot once an enemy is in reach and
   all fire together every 2 seconds, their shots arcing over as a flock.
4. **Clash:** the walls meet with a big thump and a ring of dust. The front
   holds while it fights; the lines never pass through each other.
5. **Charge:** a moment later the Tank Destroyers leave their line and go
   around the end of their own wall for the enemy Tanks, wherever they
   stand (back to their line once there are none left).
6. **All-out war:** from the clash on, nobody keeps its place or waits for
   a fight to come to it. There are no lanes: every animal charges
   whichever enemy is best for it, anywhere on the field. Fighters take a
   slot round one (below); they walk around teammates and other enemies in
   the way, round the end of a line if they must. Shooters close in until
   they're in reach and shoot over everyone (nothing blocks a shot), from
   behind the battle line. A burrower whose army is gone comes up at once.
7. **Collapse:** when animals fall, the ones behind step up into the gaps.

**Engagement slots** (`engagement` in `battle_rules.json`): only so many
fighters (anything that isn't a shooter) attack one enemy at once: 2, or 3
for a Tank (it's bigger). Each takes one of the enemy's slots, evenly
spaced round it on its own side, and stands there, never on top of
another. If its closest enemy has no free slot, it takes the next closest
that has one, so the fight spreads into clear matchups instead of one
pile. Only when every enemy it could fight is full (the last few of an
army against many) does it wait just outside reach for a slot to come
free. Shooters take no slot. **Personal space** (`spacing`): animals never
overlap, and within a little room of each other they're nudged gently
apart. Defeated animals poof away quickly (`feel.json`).

**One field and the battle line** (`line` in `battle_rules.json`). There
are no lanes: the field is one, an army stands across it as one block, and
in the war a fighter goes for the closest enemy it can take on (or the one
its class or its trick prefers), right across the field if that's where it
is. The all-out war starts once the two fronts have met, even if nobody is
in reach yet. The **battle line** sits halfway between the two sides'
front animals on the ground and moves at most 1.5 tiles a second, so it
pushes back and forth as one side wins ground: Ranged stay 1.2 tiles
behind it, shooting at what they can hit from there. The **flankers**,
whose tricks take them round the side or behind (the Tiger, Red Fox, Barn
Owl, Harbor Seal and Sunda Pangolin: the list is in the data), aren't
counted as their army's front, so one deep in the enemy's ranks doesn't
drag the line, and the Ranged, after it.

**Team colors you can read at a glance** (`feel.json`): every animal in
battle has a bold band in its team's color round its dark outline, blue
for yours and red for the enemy's, so sides read even packed close
together (3D models: a second, wider outline drawn behind the dark one;
sprites: a band round the picture). Under its feet there's only a thin
oval in the team's color, smaller than the animal (`characters`
team_ring_size). Health bars are as wide as their animal (within limits),
show once it's hurt and fade when it hasn't been hit for a while. Damage
numbers are only for strong hits (a fifth or more of the target's
health; smaller hits add to a number already showing), over the hurt
animal's head, never bigger than the animal that struck. Each squad's flag carries its class badge (the
class's color and icon, as on the cards). Every shot trails a short streak in
the shooter's team color with a ring of it round the shot, so you can see
who's shooting at whom.

**Where a blow lands** (`impacts` in `feel.json`): one chunky toy picture
with a thick dark outline pops on the target's side toward the attacker,
in the attack's own kind (claws rake, jaws snap shut, a stomp or slam
bursts in a starburst with dust puffs along the ground, a thrown thing
lands as a twinkle and puffs, spit splats, anything else a starburst), and
is gone in about 150 ms, so the attacker's swing reads through it. Each
kind has its own hit sound. Strong hits add a few dust puffs, big hits and
knockouts a starburst behind; only heavy blows shake the field, along the
blow. Damage numbers pop over the hurt animal's head, bold, in a thick
dark outline.

**See what a squad is doing:** a quick tap on a squad's banner, or on one
of its animals, picks it: its animals glow (a soft pulsing glow on the
ground, their team band thicker and brighter), its flag gets a ring, and
for a couple of seconds dashed lines show which enemy each of them is going
for, with a target ring on each. Tap it again, or tap anywhere else, to let
go. The fight never pauses or slows for it; a hold still shows the
animal's info, and while a tool is being aimed a tap is the tool's.

**Less noise where the fighting is thick** (`crowd` in `feel.json`): where
6 or more animals stand close together (within about 2 tiles), only big
hits and knockouts always show their impact and damage number; a strong
hit shows while no other number is up in that spot; smaller hits there
keep quiet (no impact, no new number; they still add to a number already
showing, and still flash the animal and drop its health bar). So who's
fighting whom, the big hits and the defeats stay easy to see. Everywhere
else hits show as ever.

**The King Cobra** stands at the very back of its army's Ranged: an animal
whose reach is at least 8 tiles (`back_reach` in `classes.json`
"formation") gets a line of its own behind every other Ranged, so its
range shows.

Once the fight starts it's the armies' own: nothing to press (the War Horn,
a once-a-fight surge, was taken out). The camera frames the whole battle line, easing in as
the armies close. The army that outlasts the other wins the round; at the
bell (40 seconds), the one with more of itself left. Everyone marches,
shoots and charges in unison; small random differences are kept only for
standing about (breathing, fidgets, blinks, faces). The biggest armies (40 a
side) run smoothly on an iPhone; Profile > Developer tools > Big army test
checks it.

**Big moments:** reaching 3 stars ("3 STARS!", stars and confetti), a
flawless round ("FLAWLESS!"), and winning a match after being 2 rounds down
("Comeback Victory!"). Timings and particle counts are in `feel.json`.

**Rival Rangers** (`game/data/rivals.json`, `scripts/battle/opponents.gd`):
you play against named Rangers, not random usernames. Each arena has 2 or 3
regulars and one **boss** (38 in all), each with a cartoon portrait (drawn in
code from `look` in `rivals.json` until there's painted art), a personality
line, a banner, a favorite class or way of playing, and emotes for the
start, their big hits, and rounds going their way or not.

- **VS screen** before every match: their portrait and banner on top, yours
  below, a VS that slams down, their line and favorite class, and an ARENA
  BOSS ribbon for a boss. Tap to go on (or it goes on by itself).
- **In the match** their badge shows their portrait. They emote (a speech
  bubble and a change of face) when the match starts, on their first big hit
  of a round, and when they win or lose a round, at most one every few
  seconds. At the end they react to the result.
- **Ways of playing** (`style`): a favorite class they pick more of, and how
  much they like stars over new animals, and tools. 0.5 is ordinary.
- **Bosses guard promotion.** When a win could take you to the next arena
  (within `boss_within_trophies`), you face that arena's boss. Beat the boss
  and you go up; regular wins stop just short of the next arena. In the top
  arena the boss turns up once you're `top_arena_boss_after` trophies in, then
  joins the regulars for rematches. The home screen shows "Boss next" when a
  boss is waiting.
- **The first win against each boss** gives `boss_reward` (1,000 gold, 100 gems
  and a Golden Cage if a slot is free; from Whispering Woods on, a Moonlit
  Cage with one Mythic instead), with a "BOSS DEFEATED!" banner,
  fireworks and coins, and a gold box on the results.
- **Difficulty:** the arena (0 in the first, 1 at the top) plus the rival's
  own `skill`, plus `boss_skill` for a boss. After `ease_after_losses` (3)
  losses in a row, the next rival is quietly easier: `ease_amount` less
  difficulty and cards `ease_card_levels` lower. Nothing on screen says so.
- Timings and sizes for the VS screen and emotes are in `feel.json` ("rivals").

**Bans.** Once you own 11 animals, every match starts with bans
(`scripts/ui/ban_screen.gd`, rules in `scripts/draft/ban_phase.gd`, numbers
in `draft_rules.json` "bans"). A coin flip decides who bans first; then you
and the rival take turns, 3 bans each (you, rival, you, rival, you, rival).
Nobody can use a banned animal that match: not in a deck, never offered,
never in an army. The screen is a grid of big cards (yours and every animal
the rival could bring), a big "Your turn" / "Rival's turn" banner and each
side's three ban slots; on your turn tap a card and BAN; the rival thinks a
second (dots bouncing) and bans one of yours, going for what beats its
favorite class (`threats`), your best-leveled and strongest first, but
never more than one of your Mythics a match (`most_mythic`: before, it
banned one of your Mythics in 90% of matches, `tests/ban_report.tscn`). Every
ban stamps a big red X on its card with a thump. You can always fill a
deck: 11 is a deck plus the rival's 3 bans, and a ban of one of your own is
refused if it could leave you short. The first time, one line explains it.
With fewer than 11 animals, matches go straight to your deck.

**Your deck of 8.** DRAFT DUEL opens your deck before every match (after
the bans): 8 big slots filled with your last deck, your collection below
(tap a card to add or take it out). A slot that held a banned animal shows
empty for you to fill, and banned animals are crossed out. START (once all
8 slots are full) saves it and begins the match, so it's one tap if nothing
changes. **Edit Team**, over your squad on the home screen, opens the same
screen with no match after: SAVE keeps the new deck and goes back to the
menu (Back leaves it as it was).
Round 1 offers exactly those 8, and you pick 3 to start. From round 2 the
options are 4 animals from your deck's 8 (the computer gets the same).

### Pick It

A second way to play Draft Duel, chosen under the DRAFT DUEL button
(**Classic** or **Pick It**, remembered in the profile; `ModeSwitch`).
Rules in `scripts/draft/draft_match.gd` (mode "turns"), numbers in
`draft_rules.json` "turns". There's **no ban phase**: DRAFT DUEL goes
straight to your deck.

- **One shared row.** Both players pick from the same row of animals, made
  from both decks together (topped up with the starting cards, then each
  arena's, to 16 different animals, so two new players with the same deck
  still have plenty). Round 1's row has 8 animals, later rounds' 4, rarer
  ones less often.
- **One pick at a time, in turn.** Snake order: first, second, second,
  first, first, second (3 picks each). A coin flip decides who picks first
  in round 1; after that the first pick goes to each player in turn.
- **What one takes, the other can't.** An animal you take is yours for the
  whole match: it's never offered to the other player again (the row is
  only animals nobody has taken). More squads of it, or stars, are picks
  from your own army, on your turn. On the row, your picks get a green
  check and the other player's a red lock.
- **Each pick has a clock** (`turn_seconds`, 15). The title says "Your
  turn!" or "Their turn", and in place of the Fight! button a bar drains
  with the seconds left (green, red for the last 5, gray on their turn; the
  last 3 tick). When yours runs out, TIME'S UP! and the computer makes the
  pick for you. The rival takes a second or two over each of its picks.
- No taking picks back and no Ready: the fight starts once neither player
  has a pick left (a player with nothing left to pick is skipped).
- No tools are offered in Pick It. Against a rival it counts for
  trophies like a Classic match; with a friend, the host chooses the mode.
Every card
fights at its level. The computer opponent builds its own deck of 8 from the
animals unlocked up to its arena (topped up to 8 from the starting cards in
the first arenas), leaning toward its favorite class
(`deck_favorite`) with at least one of each class (`DraftBot.build_deck`),
and its cards are leveled like yours on average.

New players start with 8 animals across all five classes, which are also
their first deck: Brown Bear and Snapping Turtle (Tank), Wolf Pack and Wild
Boar (Tank Destroyer), Gray Squirrel and Striped Skunk (Ranged), Peregrine
Falcon (Air), Red Fox (Specialist) (`starting_cards` in
`game/data/progression.json`; the Net and the Air Horn too, when Ranger
tools are on). A save with too few animals for a deck gets all the
starting cards, then the first arena's animals if it still needs more.
Deck size is `deck_size` in
`game/data/draft_rules.json`.

**Tuning** is in `game/data/draft_rules.json` (wins needed, picks, deck
and army size, options, tools, stars), `game/data/classes.json` (counters,
squads, formation, traits) and `game/data/battle_rules.json` "army" (the
march, volleys, clash, charge, and `damage_pct`: how hard every army animal
bites, which sets how long fights take). Four bot-vs-bot reports (`TRY=`
tries other numbers in any of them without touching the data:
`tests/try_numbers.gd`):

- `tests/draft_report.tscn`: whole matches. A run of 100: about 5 rounds a
  match, fights about 26 seconds, 95% end in a wipe-out, about 19 animals a
  side per fight (80 on the field at most). Each class wins 49% to 51% of
  the fights its herds are in. It also counts the fights one herd had more
  cards of a class than the other, in rounds 1 to 3 and later: the herd
  with more Air wins 60% of the first and 39% of the later ones (before
  the low-flier rules: 81% of the first, 74% of them all). And the fights
  the loser spent a second or more with animals left but none that could
  reach an enemy: 5% (16% before). `ROUNDS=3` plays only the first rounds.
- `tests/class_report.tscn`: armies of one class against another (4 cards
  each, 60 fights a pair). Every class beats two and loses to two: Tank
  Destroyers beat Tanks 95% and Air 80%; Ranged beat Air 88% and Tank
  Destroyers 60%; Tanks beat Ranged 100% and Specialists 75%; Air beats
  Tanks and Specialists 100% (they can't reach it, a Dragon aside);
  Specialists beat Tank Destroyers 98% and Ranged 97%. Across the classes:
  Air 58%, Specialists 55%, Tank Destroyers 54%, Tanks 45%, Ranged 38%
  (they're no army-winner alone). Before the low-flier rules Air won 75%
  (everything but Ranged 100%) and Tank Destroyers 40%. `ONLY=air` runs one
  class's pairs and `DETAIL=1` prints every fight. Armies of one class are
  a test of the counters, not of how matches go: for that, the draft
  report.
- `tests/herd_report.tscn`: two random herds of 3, 6 or 9 cards, and how
  often the one with more cards of a class wins. A class can be fair in
  big herds and decide the small ones (or the other way round).
- `tests/power_report.tscn`: each animal's power (see ROSTER.md, which
  also says which cards are off their targets today). `TRY=` works here
  too.

To tune the classes the squad shares were set first (Tanks 150% health and
130% bite with armor against everyone but Tank Destroyers, which do +200% to
them; Tank Destroyers 2 x 66%; Ranged 3 x 35% / 32%; Air 2 x 59%;
Specialists 140% / 135%), then each animal's own health and bite. Since
every card became a group sized by its animal's build (November 2026), a
card's animals share those same totals, and `groups.tune` in
`classes.json` holds the cards a bigger group changed the worth of.

**Removed:** the shop, Acorns (costs, rerolls, interest, win streak and loss
bonuses), hearts, manual placement, habitat synergies, per-animal abilities
(animals now fight by class; their old ability names are kept in the data for
flavor only), and moods. Draft Duel also used to have a gambling layer (a
Bookie, a halftime Pot, a Mystery Crate, trophy stakes). It's all in the git
history.

## Rarity = how endangered the animal is

| Rarity    | Real-world status (IUCN Red List) | Starts at level | Card color |
|-----------|-----------------------------------|-----------------|------------|
| Common    | Least Concern                     | 1               | Silver     |
| Rare      | Near Threatened or Vulnerable     | 3               | Orange     |
| Epic      | Endangered                        | 6               | Purple     |
| Legendary | Critically Endangered             | 9               | Teal       |

Each animal's detail screen shows its real status. A test checks that every
animal's rarity matches its status. IUCN statuses change over time, so
re-check them before launch.

## Animals

The game has **35 animals**: 13 Common, 6 Rare, 6 Epic, 5 Legendary and 5
Mythic, 7 Tanks, 7 Tank Destroyers, 7 Ranged, 6 Air and 8 Specialists. The
roster was cut from 122 so each animal stands out and decks are easy to
build; the other 87 are archived in `game/data/animals_archived.json` with
their art kept (left out of the web build). A save that owned an archived
animal keeps its level aside (`archived_cards`), and gets it back if the
animal returns. Each animal is modeled, painted and animated (see
[ART_DIRECTION.md](ART_DIRECTION.md)). [ROSTER.md](ROSTER.md) lists every
animal with its class, row, rarity, arena and power, and the archived ones.

**Mythic** is the rarity above Legendary, for creatures from myth and
legend: they start at level 11, have a rose-pink card with the biggest show
of all (see Card show below), and a Ranger Journal on their card that tells
the real animal behind the legend. They come from Moonlit Cages and as a
rare extra in big cages (see Cages).

### Card show

The rarer a card, the more it shows off (`scripts/ui/card_show.gd`, numbers
in `feel.json` "card_show", colors in `ui_style.json` "show_*"), on every
card: Your Deck, the bans, the Animals tab, the shop, Pick 3 and cage
openings.

- **Common:** plain.
- **Rare:** a soft shine on the frame and a little glint in its corner.
- **Epic:** a band of light sweeping across the picture now and then, and a soft glow.
- **Legendary:** a glowing edge that pulses, and sparkles drifting off the top and sides of the frame.
- **Mythic:** the rose pink frame with its rainbow sheen, a shimmering rainbow border running round it, a spark of light chasing round the rim, lots of sparkles, and light rays turning slowly behind the animal. When a Mythic is offered or picked in a match, or freed from a cage: a white flash, a burst of pink, gold and white sparkles and stars, a pop and a sound.

In big grids (Your Deck, the bans, the Animals tab, a match's army row)
cards get a lighter version: fewer sparkles and rays, a steady glow, and
they redraw only 20 times a second. Offers, picks, cage openings, the shop
and single cards get the full show. Only cards on screen move (a card
scrolled out of view costs nothing), Common and Rare cards never redraw,
and nothing is ever drawn over a card's name or level.

Each animal has:

- **A class** (and a trait for Specialists): see Draft Duel. This decides its row and what it beats.
- **Stats** at its starting level: hitpoints, damage, hit speed, speed and range (a squad's animals each get their class's share: see Squads).
- **A habitat** (flavor: the color of its card window) and **tags** like Canine or Big Cat.
- A **power** number (2 to 8, the old shop cost) the computer opponent uses to judge it. The old ability names stay in the data for flavor; they don't do anything in a fight.

### Sorting

Wherever animals are listed, a row of four chunky buttons sorts them:
**Level, Rarity, Class, Biome** (`game/data/sorting.json`,
`scripts/ui/animal_sort.gd`, `sort_bar.gd`). It's on Your Deck, the ban
screen, the Animals tab, and inside a match on the round 1 starters and on
your army row (a slimmer bar there, above the list it sorts, so it never
covers the offers, the pick slots or Fight!).

- The chosen button is lit, with an arrow; tapping it again flips the order.
- **Level:** highest first. Animals you don't own yet always come last, both ways.
- **Rarity:** Mythic first. **Class:** Tank first (classes.json order). **Biome:** by habitat (habitats.json order); Mythics have no real habitat, so they get a **Legends** group of their own.
- Ties fall back to rarest first, then the name, so the order never jumps about. Tools come after the animals, in their own group.
- Each sort shows a header for each group (its icon and name in its color, and how many). Inside a match, where headers don't fit, the first card of each group gets a small tag (round 1) and a thin divider stands before each group (your army row).
- Each screen remembers its own choice (saved in the profile, `sort`); until you pick, Your Deck, the bans and a match sort by class, the Animals tab by rarity.
- Sorting only changes the order on screen: picks, bans, your deck and your army stay as they are. On the Animals tab, the animals you don't own yet sort the same way and stay locked.

### The roster

| Animal | Rarity | Class | Unlocks in |
|---|---|---|---|
| Brown Bear | Common | Tank | 4. Whispering Woods |
| Snapping Turtle | Common | Tank | 5. Misty Marsh |
| Giant Panda | Rare | Tank | 10. Cloudpeak Mountains |
| Hippopotamus | Rare | Tank | 5. Misty Marsh |
| Asian Elephant | Epic | Tank | 9. Emerald Jungle |
| Black Rhino | Legendary | Tank | 12. Last Sanctuary |
| Yeti | Mythic | Tank | 8. Frozen Tundra |
| Honey Badger | Common | Tank Destroyer | 6. Sunbaked Savanna |
| Wild Boar | Common | Tank Destroyer | 2. City Park |
| Wolf Pack | Common | Tank Destroyer | 4. Whispering Woods |
| Lion | Rare | Tank Destroyer | 6. Sunbaked Savanna |
| Komodo Dragon | Epic | Tank Destroyer | 11. Coral Coast |
| Tiger | Epic | Tank Destroyer | 8. Frozen Tundra |
| Cerberus | Mythic | Tank Destroyer | 12. Last Sanctuary |
| Gray Squirrel | Common | Ranged | 1. Rescue Center |
| Raccoon | Common | Ranged | 1. Rescue Center |
| Striped Skunk | Common | Ranged | 2. City Park |
| King Cobra | Rare | Ranged | 9. Emerald Jungle |
| Wild Bactrian Camel | Epic | Ranged | 7. Red Rock Canyon |
| Sumatran Orangutan | Legendary | Ranged | 12. Last Sanctuary |
| Unicorn | Mythic | Ranged | 4. Whispering Woods |
| Barn Owl | Common | Air | 3. Prairie Fields |
| Peregrine Falcon | Common | Air | 1. Rescue Center |
| Harpy Eagle | Rare | Air | 3. Prairie Fields |
| Hyacinth Macaw | Rare | Air | 9. Emerald Jungle |
| California Condor | Legendary | Air | 7. Red Rock Canyon |
| Dragon | Mythic | Air | 10. Cloudpeak Mountains |
| Electric Eel | Common | Specialist (Stun) | 5. Misty Marsh |
| Harbor Seal | Common | Specialist (Splash) | 11. Coral Coast |
| Red Fox | Common | Specialist (Burrow) | 1. Rescue Center |
| Mountain Gorilla | Epic | Specialist (Stun) | 10. Cloudpeak Mountains |
| Red Panda | Epic | Specialist (Slow) | 10. Cloudpeak Mountains |
| Pygmy Three-toed Sloth | Legendary | Specialist (Slow) | 12. Last Sanctuary |
| Sunda Pangolin | Legendary | Specialist (Burrow) | 9. Emerald Jungle |
| Kraken | Mythic | Specialist (Splash) | 11. Coral Coast |

Every arena unlocks at least one animal.

## Arenas and trophies

You win and lose **trophies** in battles. A win against an even opponent is +30 and a
loss is -30. Beating someone with more trophies gives more, and losing to someone with fewer
costs more (always 20 to 40). Trophies decide your arena, and each arena adds
new animals to your cages. To move up you beat the arena's **boss** (see
Rival Rangers): it shows up when a win could take you over, and regular wins
stop one trophy short. Most arenas have a **floor**: once you reach one,
you can't drop back below it. The top two arenas don't, to keep some stakes.

| # | Arena | Trophies | Floor | New animals |
|---|---|---|---|---|
| 1 | Rescue Center | 0 | yes | Gray Squirrel, Peregrine Falcon, Raccoon, Red Fox |
| 2 | City Park | 300 | yes | Striped Skunk, Wild Boar |
| 3 | Prairie Fields | 600 | yes | Barn Owl, Harpy Eagle (R) |
| 4 | Whispering Woods | 1,000 | yes | Brown Bear, Wolf Pack, Unicorn (M) |
| 5 | Misty Marsh | 1,400 | yes | Electric Eel, Snapping Turtle, Hippopotamus (R) |
| 6 | Sunbaked Savanna | 1,800 | yes | Honey Badger, Lion (R) |
| 7 | Red Rock Canyon | 2,300 | yes | Wild Bactrian Camel (E), California Condor (L) |
| 8 | Frozen Tundra | 2,800 | yes | Tiger (E), Yeti (M) |
| 9 | Emerald Jungle | 3,400 | yes | Hyacinth Macaw (R), King Cobra (R), Asian Elephant (E), Sunda Pangolin (L) |
| 10 | Cloudpeak Mountains | 4,000 | yes | Giant Panda (R), Mountain Gorilla (E), Red Panda (E), Dragon (M) |
| 11 | Coral Coast | 4,600 | no | Harbor Seal, Komodo Dragon (E), Kraken (M) |
| 12 | Last Sanctuary | 5,300 | no | Black Rhino (L), Pygmy Three-toed Sloth (L), Sumatran Orangutan (L), Cerberus (M) |

New players start with the 8 starting animals (see Draft Duel); the rest are
found in cages.

### Terrain

Every arena's field has ground of its own (`game/data/terrain.json`), so
where you fight changes what you should bring. Four kinds:

- **Slow ground** (river, pond, waterhole, shallows, snowdrift): walkers
  wade through at 55% speed. A marching army keeps pace with its front rank,
  so the whole block slows down crossing it. Fliers and diggers underground
  cross freely.
- **Fast ground** (ice, a path): walkers move 40% faster.
- **Cover** (tall grass, reeds, ferns): an animal standing in it takes half
  damage from shots (attacks from beyond 1.5 tiles). Bites and claws are
  unchanged. A leafy shield flashes when cover softens a shot.
- **Rocks** (boulders, red rocks, flower beds): walkers go round them.
  Fliers, diggers and shots pass over.

| Arena | Ground | Plays to |
|---|---|---|
| Rescue Center | Tall grass on both flanks | Tanks, Tank Destroyers |
| City Park | A fast path down the middle between two flower beds | Tank Destroyers |
| Prairie Fields | A band of tall grass across the middle | fighters, not shooters |
| Whispering Woods | Rocks split the middle, ferns on the flanks | Air |
| Misty Marsh | A river across the middle, reeds on the flanks | Ranged, Air |
| Sunbaked Savanna | A waterhole in the middle, tall grass on the flanks | Air |
| Red Rock Canyon | Big red rocks close in the flanks | Ranged, Specialists |
| Frozen Tundra | A frozen lake (fast) in the middle, snowdrifts (slow) on the flanks | Tank Destroyers, Tanks |
| Emerald Jungle | Thick ferns in the middle | Tanks, Tank Destroyers |
| Cloudpeak Mountains | A snowfield across the middle, boulders | Air, Ranged |
| Coral Coast | Shallows on both flanks, rocks by the middle | Air, Specialists |
| Last Sanctuary | A pond, rocks and tall grass: a bit of everything | anything |

Both sides always meet the same ground: every patch off the middle has a
twin turned half way round. Patches keep their size when the field grows for
big armies, and the armies always start clear of them. Against a friend you
play on the host's arena.

The player sees it everywhere it matters: the deck screen before a match and
the VS screen say what the arena's ground does, the pick screen shows it over
the army's view, and holding any patch of ground (picking or fighting) shows
its name and what it does. Animals wading through water or snow ripple.

The computer plays the ground too: a rival's deck leans to the classes the
arena favors (`favors` in terrain.json, `deck_terrain` in draft_rules.json
"bot"), and so do its picks (`terrain`).

The props are rendered in Blender like the arena scenery
(`tools/creatures/terrain_props.py`, into `game/art/terrain/`); water, ice,
snow and paths are painted by the game (`scripts/battle/terrain_view.gd`).

### The home screen

The Battle tab is home. Your deck's animals stand together in your arena as
live toys (tap one and it hops and celebrates); under them, the arena's name
on a sign and your trophies toward the next arena (tap either for the Trophy
Road; "Boss next" when a boss is waiting). Then the DRAFT DUEL button, and
your four cage slots on a shelf: an empty slot, a cage waiting, one being
unlocked (it rattles), one ready to open (it glows). The bar at the top has
your banner (tap it for your profile), gold and gems; the bar at the bottom
the five tabs: Shop, Animals, Battle, Clan, Events. How it looks is in
ART_DIRECTION.md ("The menus: toys and painted wood").

### Ranking (with online play)

- **Global and local leaderboards** by trophies.
- **Seasons** (proposal): above Last Sanctuary, a monthly ranked league with
  tiers (e.g. Bronze to Apex) that reset each season, with end-of-season
  cages and a banner for your best tier.
- **Matchmaking** by trophies. Bots fill in while the player count is small,
  so nobody waits forever.

## Leveling animals

All cards share a **max level of 14**, and rarer cards start higher. Upgrading needs
**copies** of the animal from cages or the shop, plus **gold**. Every level adds **10%**
to hitpoints and damage. Example costs for the next level:

| Upgrade to level | Common copies | Rare copies | Epic copies | Legendary copies | Gold |
|---|---|---|---|---|---|
| 2  | 2   | -  | -  | -  | 5 |
| 4  | 10  | 2  | -  | -  | 50 |
| 7  | 100 | 20 | 2  | -  | 1,000 |
| 10 | 800 | 200 | 20 | 2 | 8,000 |
| 14 | 5,000 | 1,250 | 200 | 20 | 100,000 |

Each upgrade also gives **Ranger XP**. The full tables are in
`progression.json`.

## Ranger Level (account level)

- XP comes from upgrading animals, +10 per win and +4 per loss.
- 20 levels to start.
- Levels unlock banners, icons and emotes. Later, gameplay boosts could be
  added if wanted.

## Cages (chests)

Win a battle and you get a cage if one of your **4 cage slots** is free. Wins
follow a repeating cycle: mostly Twig, some Iron, the occasional Golden and
Crystal. Only **one cage unlocks at a time**. Gems finish the timer instantly
(6 gems per hour left).

| Cage | From | Unlock | Animals (Arena 1 / +per arena) | Guaranteed | Shop price |
|---|---|---|---|---|---|
| Twig Cage | Wins | 3h | 12 / +2 | 1 Rare | - |
| Iron Cage | Wins | 8h | 30 / +6 | 3 Rare | - |
| Golden Cage | Wins | 12h | 60 / +10 | 6 Rare, 1 Epic | - |
| Crystal Cage | Wins, Shop | 24h | 120 / +20 | 20 Rare, 4 Epic | 500 gems |
| Grand Enclosure | Shop | 24h | 300 / +40 | 50 Rare, 10 Epic | 1,500 gems |
| Sanctuary Cage | Shop (from Arena 4) | 24h | exactly 1 | 1 Legendary | 500 gems |
| Moonlit Cage | First win against each boss from Whispering Woods on | 24h | exactly 1 | 1 Mythic | never sold |

**Mythics** come their own way: every Moonlit Cage holds one, and a Crystal
Cage has a 3% chance of one Mythic on top of its other animals, a Grand
Enclosure 6% and a Sanctuary Cage 15% (`mythic_chance` in cages.json, rolled
once per cage, shown with the odds). Twig, Iron and Golden Cages never have
one, and no cage holds a Mythic until you've reached the arena of at least
one.

How a cage fills:

1. Guaranteed cards first.
2. Every other card rolls its rarity separately using the cage's odds.
3. Cards of the same rarity are grouped into a few stacks of different animals.

Only animals from arenas you've reached can drop. If a rarity isn't unlocked
yet, its odds and guarantees pass down to the next rarity.

**Odds disclosure:** Apple and Google both require showing loot box odds
before purchase, so every cage has a "See odds" button with the exact
chances for your arena. Some countries, such as Belgium, treat paid loot boxes
as gambling. We'll need a plan for those regions before launch: hide paid
cages there, or sell animals directly.

The opening screen is the fun part: tap to open, then tap through each reward,
with a big **NEW ANIMAL FREED!** for first finds, and a summary at the end.

## Shop

- **Daily Animals:** three offers that change every day (UTC): a Common (x20), a Rare (x5) and an Epic (x1). Only animals you already own are offered, for gold.
- **Cages** for gems, each with an Odds button.
- **Gold** for gems, in three sizes.
- **Emotes and banners** for gems.
- **Gems** for real money, once the store accounts exist.

## Player customization

- **Banners** (12): background and border colors behind your name. You unlock them by reaching arenas or Ranger levels, or buy them.
- **Icons** (14): your avatar. Many unlock when you **find a specific animal**, e.g. the Axolotl icon.
- Unlock rules are data: `default`, `ranger_level`, `arena`, `animal` or `shop`.

## Emotes and quick chat

- **12 emotes**, each an animal with a caption (*Laughing Hyena: "Hee-hee-hee!"*, *Crocodile Tears: "Boo-hoo..."*). Four are free; the rest unlock by level or arena, or in the shop.
- **8 quick chats:** "Good luck!", "Well played!", "Wow!", "Thanks!", "Good game!", "Oops!", "Nice one!", "Free the animals!"
- A 2-second cooldown, and a **Mute opponent** button.
- There's deliberately **no free typing in battles**. That keeps matches friendly
  and avoids needing chat moderation, which matters because an animal game
  will attract kids.

## Clans (planned, needs online play)

- Up to **50 members**, with roles **Leader, Co-leader, Elder and Member**. Clan settings: open, invite-only or closed, and a minimum trophy count to join.
- **Clan chat:** we need to decide on quick chats and emotes only, or free text with a word filter, reporting and moderation. That decision depends on the target age (see the roadmap).
- **Animal requests:** ask for copies of an animal every few hours. Clanmates donate and earn gold and Ranger XP.
- **Friendly battles** with clanmates and friends, which don't change trophies.
- **Clan Wars** (proposal): a weekly event where each member gets a few war battles a day. Wins earn points for the clan. Clans are matched in groups of about 5, and the final ranking gives Clan Cages to everyone who took part.

## The fight

**The field:** 12 tiles wide and 16 long at its smallest (`field` in
`draft_rules.json`), with a halfway line and a fence around it; the
armies' front lines start 3 tiles from the middle, 6 apart. You play from the bottom. Each class lines up across the field:
front row 2.2 tiles back from the middle line, middle row 4.4, Air 5.5 and the
back row 6.6 (`rows` in `classes.json`). A row with too many animals for one
line gets more lines behind it, every other line shifted half a place so
nobody hides behind another, and the rows behind it move back to make room.

**Big herds** (`field` in `draft_rules.json`): the field grows, keeping its
shape, when an army's lines wouldn't fit otherwise (up to twice its
smallest size). The rows spread wider and deeper with it, and the camera
keeps framing the animals (the arena picture grows with the field, and
mirrored copies of its edges fill a tall screen). Big fights also keep their effects in
check (`crowd` in `feel.json`). From 24 animals on the field:
- only so many hit impacts and damage numbers show at once, and the biggest
  hits take the place of the smallest;
- bursts use half their particles;
- fewer impact pictures stay on the screen at once;
- the animals use a plain look that draws faster.

**How animals behave:**
- **Targeting rules** (the same in every fight: `targeting` in
  `battle_rules.json`, `scripts/battle/targeting.gd`). Every animal goes
  for the closest enemy it can attack, unless its ability or class says
  otherwise: Tank Destroyers go for a Tank within 7 tiles first, Ranged for
  Air within 7; the Wild Boar's nearest Tank, the Honey Badger's biggest
  enemy, the Komodo Dragon's next unpoisoned enemy, the Barn Owl's and the
  Red Fox's enemy Ranged, the Raccoon's back ranks (Food Bait close by
  comes first). With none of those about, it takes the closest. Once it
  has a target it commits to it, and only switches when:
  1. its target falls, can't be attacked any more (burrowed, hidden, flown
     off for a ground fighter) or can't be reached;
  2. **threat response**: an enemy attacks it, or a teammate right next to
     it, from up close (1.2 tiles) while it's busy with something further
     off: after a 1 s reaction delay it turns on the attacker, with a
     cartoon "!" over its head. The delay gives a Fox popping up in the
     backline a moment to do its damage before the backline fights back;
  3. while it's still on its way to its target (not hitting it yet): an
     enemy at least 40% closer, or one its ability or class prefers, once
     it has kept its target for 2 s.

  After any switch it keeps its new target for 2 s (unless that one
  falls), and it looks around twice a second (animals take turns), not
  every frame. An animal already hitting its target keeps on with it; only
  a threat up close turns it. The King Cobra has no back-rank rule of its
  own: it's a long-range sniper on the closest-target rule (10 tiles of
  reach, from the very back of its ranks), unlike the Raccoon. The Komodo
  Dragon's venom hop is free of the commit time (hopping on is its whole
  ability). A fighter only turns on a threat, or a closer enemy, with a
  free engagement slot.
- Up high, only Ranged and Air can hit Air; Tank Destroyers can while it's
  down low after a strike at the ground, and so can whatever a Dragon last
  struck (Low fliers, above).
- Melee range is 0.7 tiles. Speeds: Slow 0.75, Medium 1, Fast 1.5 and Very fast 2 tiles per second.

**Attack styles.** Every animal also fights in its own way, fitting the
real animal, on top of its class's job (`game/data/styles.json`, rules in
`scripts/battle/battle_styles.gd`; how they look in
`scripts/fx/style_look.gd` and `battle_field.gd`). Each reads without
words, and holding its card shows one line (8 words or fewer). Numbers are
tuned with the power report so cards of a rarity land near the same win
rate. Profile > Developer tools > Attack styles shows each one on its own
in a little fight (with a Slow button).
- Tanks:
  - **Brown Bear**, "Big swipes hit two at once.": each swipe also catches
    the next enemy in reach (35%), drawn as one wide white arc.
  - **Snapping Turtle**, "Hides in its shell when hurt.": below 40% health it
    hides for 2.5 s (taking 40% damage, not fighting), flat under a green
    shell; then not again for 8 s.
  - **Giant Panda**, "Sits down for a bamboo snack heal.": once a fight, at
    half health, it sits for 2 s munching bamboo and heals 35%.
  - **Hippopotamus**, "Thick hide bites back at attackers.": 15% of every
    bite it takes goes back to the biter, a starburst popping on the biter.
  - **Asian Elephant**, "Shields the friends right behind it.": a shot at a
    teammate just behind it hits the Elephant instead, a blue shield
    flashing up.
  - **Black Rhino**, "Charges through the enemy line first.": once an enemy
    is within 5 tiles (or the war starts), it charges 5 tiles at 2.6 times
    its speed in a cloud of dust, knocking everyone aside.
  - **Yeti**, "Pound leaves frost; a second pound freezes.": it glows icy
    blue the hit before; every third hit, the pound hits everyone around it
    (50%) and knocks them back, and leaves a frost patch (2.2 tiles, 5 s)
    where enemies on the ground move 50% and attack 40% slower, tinted icy
    with snowflakes. An enemy still on the frost when the next pound lands
    freezes solid for 2 s, in a block of ice, instead of being knocked
    back.
- Tank Destroyers:
  - **Wild Boar**, "Charges a Tank. Huge first hit.": outside an army it goes
    for the nearest Tank; it sprints at a Tank head down in a trail of dust,
    and its first hit on each Tank does double, with a slam.
  - **Wolf Pack**, "Pack bites harder on the same target.": 30% more while
    the other wolf bites the same enemy (a golden double chomp).
  - **Lion**, "Pride leader: nearby Tank Destroyers hit faster.": every 5 s
    in a fight it roars (a golden ring): its Tank Destroyers within 3 tiles
    attack 25% faster for 3 s, glowing gold.
  - **Honey Badger**, "Fearless: always picks the biggest enemy.": it goes
    for the biggest enemy within 4 tiles (if there's room round it), red
    steam puffing off it, and nothing knocks it back.
  - **Tiger**, "Circles the flank, pounces from the side.": crouched low, it
    circles 2 tiles out to its prey's side, then pounces (an orange claw
    slash); its first strike on each enemy does 1.8 times.
  - **Komodo Dragon**, "Venom bite keeps hurting; moves to the next.": its
    bite poisons for 4 s (the victim goes green); then it's off to an enemy
    not poisoned yet, straight away (no commit time for its hops).
  - **Cerberus**, "Each knockout: its next bite breathes fire.": three quick
    fiery bites (42% each), spread over the enemies in reach. Every enemy
    its bites knock out lights one of its heads (up to 3, blazing and
    sparking); its next attack spends one, breathing a 2.5-tile cone of
    fire (70 degrees) that sets everyone on the ground in it burning for
    4 s (80% of its bite a second, licked by flames).
- Ranged (every Ranged animal is a little tougher than before, 35% of its
  card's health and 32% of its bite each, so they hold up now that
  everyone fights everywhere):
  - **Gray Squirrel**, "Rapid fire: lots of little pinecones.": every shot
    is three little pinecones, a moment apart (the same damage between them).
  - **Striped Skunk**, "Stink spray hits a whole group.": a short spray (4.5
    tiles) that fans out and hits everyone in a 60-degree cone for 105%; the
    sprayed give off stink lines.
  - **Raccoon**, "Lobs trash over the line at the back.": it lobs tin cans in
    high arcs at the enemy furthest back in its reach.
  - **King Cobra**, "Sniper: shoots farthest, from the very back.": 10 tiles
    of reach; slower, harder, fast flat shots; its hood flares as it aims.
  - **Wild Bactrian Camel**, "Charges up one giant spit.": it stands still,
    cheeks puffing up, for 1.5 s, then one giant spit for 3.5 times its bite
    (its own rhythm, not the volley).
  - **Sumatran Orangutan**, "Bouncing fruit hits up to three.": its fruit
    bounces on to two more enemies (50% each).
  - **Unicorn**, "Rainbow beam pierces foes and heals friends.": a rainbow
    beam that goes on through its target, hitting every enemy along it
    (60%), and healing every teammate it passes through by 100% of its bite
    (from the back row, that's its own front line): green and rainbow
    sparkles and a "+" number.
- Air:
  - **Peregrine Falcon**, "Super-fast dives, then climbs back up.": it dives
    at 2.5 times its speed, stretched out with white speed lines, dropping
    lower (its shadow growing) as it closes in; the dive hits for 1.35 times
    in a white flash and feathers, then it climbs away for 0.6 s and dives
    again.
  - **Barn Owl**, "Silent hunter: picks off enemy Ranged.": it flies past the
    front line to the nearest enemy Ranged animal within 12 tiles; pale as a
    ghost with a misty trail, its eyes glinting as it strikes. Silent, it
    takes only 65% from Ranged (who otherwise hit Air hard).
  - **Harpy Eagle**, "Grabs a small enemy and drops it far.": every 6 s it
    snatches up a small enemy (a Ranged-sized one) it hits, flies it 4 tiles
    back over its own side, dangling and wriggling in its talons, and drops
    it with a thud (a full bite, and 0.6 s stunned).
  - **Hyacinth Macaw**, "Cracks armor: its target takes extra damage.": its
    peck leaves a blue crack mark; for 4 s that enemy takes 25% more from
    everyone.
  - **California Condor**, "Grows stronger with every nearby fall.": every
    animal that falls within 5 tiles sends a wisp into it, and it grows and
    bites 8% harder (up to 8 times).
  - **Dragon**, "Fire runs scatter foes. Its prey hits back.": it flies low
    enough that the animal it last struck can hit back (Low fliers). Every
    6 s it flies
    a run over the nearest ground enemy, breathing fire, and leaves a
    5-tile line of fire burning for 3 s (30% of its bite a second to anyone
    on the ground in it). An enemy that touches the fire panics for 1 s: a
    "!" pops up, it shakes and sweats and runs out of the flames on fire,
    still burning, and can't attack (once a run; the fearless Honey Badger
    stands firm).
- Specialists (the Burrowers still start underground; for the others the
  style is how their trait works, in place of the plain every-hit splash,
  stun or slow):
  - **Red Fox** (Burrow), "Pops up behind, hits Ranged, digs again.": it
    surfaces right behind the nearest enemy Ranged and goes for them; after
    3 hits, or when it's down to half health, it digs down again (once a
    fight) and pops up by another group of Ranged at least 3 tiles away.
  - **Sunda Pangolin** (Burrow), "Flips a Tank, then rolls into a ball.":
    it surfaces under the nearest enemy Tank and flips it onto its back (1.5
    times its bite, stunned 1.5 s, legs kicking); when hit it curls into a
    scaly ball for 1.5 s, taking half damage, then not again for 6 s.
  - **Harbor Seal** (Splash), "Belly-slides through a line, splashing all.":
    every 5 s, with an enemy within 3 tiles, it flops onto its belly and
    slides 3 tiles at it, hitting everyone it passes with a splash and
    bowling them aside.
  - **Kraken** (Splash), "Slams drag foes in, then ink blinds them.":
    every attack, purple tentacles slam its target and two more enemies
    within 2.5 tiles (everyone near a slam takes 35%), then drag them all in
    toward it, and it squirts a cloud of dark ink where it dragged them (1.3
    tiles, 0.9 s). Enemy Ranged and Air in the ink, or shooting into it,
    can't hit (their shots fizzle; ink over their eyes and a "?"); biters
    still bite.
  - **Electric Eel** (Stun), "Lightning chains through four, stunning
    them.": every 2nd hit, lightning jumps from its target through up to
    four enemies, stunning each for 0.6 s (25% of its bite to the ones it
    jumps to); it crackles with sparks the hit before.
  - **Mountain Gorilla** (Stun), "Chest-beat roar stuns everyone around.":
    every 7 s, with an enemy close, it beats its chest for half a second,
    then a shockwave: everyone on the ground within 2.5 tiles takes 30%, is
    stunned 0.8 s and knocked back.
  - **Red Panda** (Slow), "Stands tall: everyone near slows down.": every
    6 s, with an enemy within 3 tiles, it rears up tall (an orange ring) and
    everyone within 3 tiles moves 35% slower for 3 s.
  - **Pygmy Three-toed Sloth** (Slow), "Slow-motion zone: everything
    crawls, even shots.": a 2.5-tile slow-motion zone (a turning teal ring)
    goes with it: enemies in it move at half speed and attack 15% slower,
    and enemy shots at anything in it crawl (flying twice as long, and
    coming 15% slower).

**Hold for info:** holding a finger on any card (picking, offers, your army
row, the deck and ban screens, the collection), or on an animal on the
battlefield, pops up its info near the finger for as long as it's held: its
name, class icon, rarity, stars, squad size ("×3"), its attack style in one
line, and bars for Health, Damage, Speed and Range. It never pauses the
fight (`scripts/autoload/hold_info.gd`, `scripts/ui/info_pop.gd`; timing in
feel.json "info").

**3D animal viewer:** tapping an animal in the Animals tab opens it as a
real 3D model in a little scene of its habitat (a round stage with cartoon
trees, rocks, ice, reeds or city things behind it, water for Ocean and
Wetlands animals, snow, pollen, leaves, bubbles or fireflies drifting by).
Drag to spin it, pinch to zoom, tap it to make it react (a fidget, its
attack, a victory dance, a Stun animal's big wind-up, in turn); it idles and
fidgets on its own. Below it: the same info as the hold popup, its class and what the class does in a line (Tank Destroyer: "Huge damage to Tanks. Catches fliers down low."), its level
and the Upgrade button, and its Ranger Journal entry (where it lives, true
facts, how to help; for a Mythic, the legend and the real clue behind it).
An animal you haven't found shows as a dark silhouette. The model loads
when the viewer opens and is freed when it closes
(`scripts/ui/animal_viewer.gd`, `habitat_stage.gd`; models from
`tools/creatures/export_gltf.py`; settings in data/viewer.json, journal in
data/journal.json).

**3D animals:** the animals are real 3D models everywhere they move: in
fights, the army while picking, your squad on the home screen, and the arena
previews on the Trophy Road. Light models (about 3,000 triangles each, every animation a
fight plays) stand in one 3D layer whose camera looks down at the same 50
degrees as the old sprites and follows the field's camera, so each stands
exactly where its sprite would; the arena, rings, banners, effects and
health bars are unchanged, and the animals' choreography (timing, squash,
hops, flashes, knockouts) is the same. Their cartoon faces (a blink, a
squint on the wind-up, wide eyes when hit, dizzy swirls when stunned or
knocked out, drowsy, happy, smug) are drawn on the models' own eyes. The
older sprites remain as a fallback (feel.json "models" "enabled": false;
Developer tools > Big army test (sprites) compares). Cards keep their
rendered portraits (`scripts/fx/model_stage.gd`).

**Arena life:** every arena has life outside its fence, drawn under the
animals so it never covers them. The camera frames the armies, so the strip
just behind the far fence is what's on screen: a crowd of the arena's own
kind of animals watches from there, and each arena has its own touches:
Rescue Center (its sign, flags, a ranger waving, a squirrel on the rail),
City Park (pigeons pecking that scatter at big moments, a kite, park
lights), Prairie Fields (prairie dogs popping out of burrows, a tumbleweed,
a hot air balloon), Whispering Woods (a campfire, glowing mushrooms,
fireflies, an owl blinking in a tree), Misty Marsh (a river with fish
jumping, mist, egrets), Sunbaked Savanna (meerkats on lookout, an elephant
walking far off, birds flying over), Red Rock Canyon (condors circling, a
dust devil, a trail sign), Frozen Tundra (penguins and seals, northern
lights, a fox pouncing in the snow), Emerald Jungle (a monkey swinging, a
waterfall, butterflies), Cloudpeak Mountains (prayer flags, goats, clouds
drifting, an eagle), Coral Coast (the sea with a sailboat, dolphins
jumping, crabs and gulls) and the Last Sanctuary (gold banners, string
lights, fireworks). When the view already reaches the far fence (the
line-up, a fight at the back) the camera eases a little further past it so
the crowd shows; mid-field fights are framed as before. Big moments (the
clash, a knockout, a strong hit) make the crowd hop and cheer
in a wave from where it happened, flags whip, lights flare, birds scatter,
critters pop up and the Sanctuary sets off fireworks. Bigger set pieces
(benches, logs, a fountain, a ranger station and a jeep, an igloo) are
built into the arena's picture (`scripts/fx/arena_life.gd`;
data/arena_life.json; camera in feel.json "camera").

**Colors** are bold and solid everywhere: no full-screen tint or darkened
edges, arenas in their full painted colors, panels, bars and badges solid.
States are shown without see-through dimming: cards in your deck stay
bright with a green checkmark, banned cards stay in color under the red X,
disabled buttons are solid gray and light up in their color when they can
be pressed.

**On screen** there's only the score, the armies (a banner with its class
icon over each group, health bars on hurt animals); no
words float up over the field. After a fight the new score pops up big over
the field and flies into the score bar.

**The end:** a fight is over when a herd is wiped out, or after 40 seconds.
The fight engine is deterministic: the same herds, seed and actions always
play out the same way, which online play will rely on.

**The pace:** every fight plays 1.35 times as fast as the rules run it
(`feel.json` "choreography" `fight_speed`): the march, every step, swing
and shot, the effects and the camera alike, so nothing in a fight changes
but how long it takes to watch. The times in this document are the rules'
own: the 40-second bell rings 30 seconds after the fight starts. A fight's
opening beat and its ending (the last knockout, the celebration) keep
their own pace. (It was 1.25 before every card became a group: a fight
between whole groups runs about a tenth longer by the rules' clock, 26
seconds on average, and 1.35 keeps it near 19 seconds on the screen.)

## Ranger tools

**Switched off for now** (November 2026: `offer_tools` 0 in
`game/data/draft_rules.json`). While they're off none are loaded, so
nothing offers, drops, lists or shows one: Draft Duel offers animals only,
cages hold animals only, the collection and the trophy road show none, and
the computer has none. The tools a player already owns are kept aside in
their save (`archived_cards`) and come back, at their levels, when
`offer_tools` is 2 again. What they do is still in the game and tested
(`scripts/battle/tool_effects.gd`), as it was:

Picked like animals, kept on your tool belt (2 at most) and used once each
fight, anywhere on the field:

| Tool | Rarity | Unlocks | What it does |
|---|---|---|---|
| Net | Common | Arena 1 | Enemies in a 2-tile area are stuck for 2.5s and take 40 damage |
| Air Horn | Common | Arena 1 | 145 damage in 2.5 tiles and knocks enemies back |
| Food Bait | Rare | Arena 2 | A snack that enemy ground animals within 5 tiles go for, for up to 7s |
| Medkit | Rare | Arena 3 | Heals your animals in 3 tiles for 440 |
| Tranquilizer Dart | Epic | Arena 5 | Puts the closest enemy animal to sleep for 4s |
| Signal Flare | Epic | Arena 6 | 340 damage in 2.5 tiles |

Tools level up like animals (+10% damage or healing per level). New players
start with the Net.

## Computer opponent

The opponent is a Rival Ranger (see Draft Duel) played by this bot. It plays
Draft Duel through the same calls as a person, so it follows the same rules:

- **Picks:** it scores each option and each possible star (`bot` in
  `draft_rules.json`). Every pick costs the same, so what counts most is what
  its herd needs against yours (`bot` `needs` in `draft_rules.json`): Tank
  Destroyers against your Tanks and Air, Ranged against your Air, Air against
  your Tanks and Specialists but not into your Ranged or Tank Destroyers, a
  Tank to shield its own Ranged, and classes it doesn't have yet. An animal's power only tips the
  balance, and tools are worth more once its herd is big. It goes by your herd
  as it was when the round's picking started, as you do: it can't see your new
  picks either. Starters favor a spread of classes, and a little luck plays a
  part.
- **Fighting:** it rallies where two or more of its animals are fighting, uses damage tools on groups, the Medkit on its hurt animals, the Dart on your biggest animal and Food Bait in front of its herd.

**Difficulty grows with your arena:** it picks less randomly, pays more
attention to counters, and uses tools sooner and on smaller groups. Each rival
adds its own skill, bosses more, and it eases off quietly after 3 losses in a
row. **Personality** (the rival's `style`): a favorite class it picks more of,
and how much it likes stars over new animals, and likes tools. The same bot can
later fill online matchmaking when few players are on.

**Balance.** All animal stats were first tuned from about 7,000 bot battles
in the old Classic mode. Draft Duel's open field and herds change what's
strong, so they need a new pass from real play, with the Draft Duel report
as a guide.

## Playing a friend

**Play a Friend** (under the Draft Duel button) is a Draft Duel against a
friend on another phone, just for fun: no trophies, gold or cages. One of you
taps **Host a Game** and gets a 4-digit code; the other taps **Join a Game**
and types it in on a keypad. You each pick from your own deck at your own card
levels; there's no ban phase. The host chooses Classic or Pick It (the
same switch as on the Battle tab); in Pick It you share one row and take
turns, as above. Each of you sees the match from your own side:
your army at the bottom in your color, the friend shown with their player icon
and banner.

**How the phones connect (no accounts, no server of ours).** Both phones meet
on a free public PeerJS signaling server (`online.json` `signal_url`): the
host waits there under its code, the joiner sends it an offer, and the two
swap what they need to connect (free public STUN servers help them find a way
through home routers). Then they talk directly, phone to phone, over WebRTC.
This works in the web version of the game. It can fail on some wifi networks
that block direct connections; the screen then says to try again or another
wifi. A relay (TURN) server would fix those cases, but costs money to run.

**How the match stays the same on both phones.** Both phones run the same
match from the same seed (the host picks it) and send each other only their
moves: picks, stars, extra squads, take-backs and Ready while picking (made
at once on the phone that made them, and on the other as soon as they
arrive: the armies come out the same whatever order they arrive in), and the
tools while fighting (when tools are on). A tool goes off a few fight
ticks after it's pressed (`input_delay_ticks`, about a third of a second), at
the same tick on both phones, and neither phone ever runs ahead of what it
has heard from the other. After each fight the phones compare a fingerprint
of the field. Both phones must run the same build of the game (they check when
they connect). If the friend leaves or the connection drops, the match ends
with a message.

## Still open

1. **Match length:** best of 7 runs about 5 rounds against the bot, with fights of about 21 seconds. Real players may want a shorter match on a phone.
2. **Balance:** all stats are first guesses from the old mode. Playing a lot of Draft Duel is the only way to really tune them.
3. **Terrain balance:** each arena's ground (see Terrain) is a first guess. How much it should swing a match (cover at half damage, water at 55% speed) needs real play.

Settled: the bot gets harder as you climb (yes); Classic battle, dens and the river are gone (Draft Duel is the game); new players start with 5 cards (see Draft Duel).
