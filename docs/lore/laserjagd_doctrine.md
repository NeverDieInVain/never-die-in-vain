# Laserjagd doctrine: the two schools (lore note)

The Developer's observation from play (2026-10-26): there are two real ways to fly a Laserjagd, and both
are legitimate. The fiction should acknowledge both, argue about them, and never call either one wrong.
Use this for briefings, Yashiro's lectures, wingmate banter, the ARCHIVE's MANUALS, and AI pilot
personalities.

## 1. The strike: "go in hard"
Full speed at NOE, straight onto the groups. Guns blazing, chaff thrown to cross the last stretch,
kill the Laser-class as fast as possible, then break out before the swarm closes.
- **Risk:** a lot at once. Speed into a mass of BETA, a sight line opening at the wrong moment, one
  bad landing among the herds.
- **Why it works:** the fight is short. The less time spent in the herd, the fewer chances for the
  Grappler you didn't see, the Destroyer charge from behind, or the empty magazine. Exposure is
  measured in seconds.
- **Who flies it:** aces and confident leads. It needs skill, nerve and a wing that keeps up.
- **The pilots' phrase for it:** *"Get in, get it done, get out."*

## 2. The grind: "slow and methodical"
Work in under the ceiling and shoot a path through the swarm, group by group, holding formation and
covering each other.
- **Risk:** less per moment, more in total. Every extra minute in the herd is another chance for
  something to come out of the dust.
- **Why it works:** it forgives less skilled pilots and keeps the wing together. Fewer people die
  to their own mistakes.
- **Who flies it:** green flights, cautious leads, and battered wings with no margin left.
- **The pilots' phrase for it:** *"Slow is smooth, smooth is alive." The veterans' reply: "Until the
  Grappler you never saw."*

## How the world talks about it
- **Instructors (Yashiro):** she teaches both. The grind first, because it keeps rookies alive while
  they learn. Then she shows them the strike, and is honest that it's how the best pilots survive,
  and how the worst die.
- **Kurenai:** she prefers the strike. Hotaru Flight's fate taught her that lingering kills too.
  She won't order it on a green wing.
- **Kuze / command:** they care about the outcome, not the method. The bombers need an open sky by the deadline.
- **Wingmates:** good material for lounge arguments and personality traits. A cautious pilot grumbles
  after a hard strike; an aggressive one is impatient on a grind.
- **Doctrine manuals (ARCHIVE):** "There is no safe Laserjagd. There is only short exposure or long
  exposure. Choose the one your flight can survive."

## Design notes
- The mission should support both. Don't tune it so only one works:
  - the strike needs speed to stay viable (MISSION_RULES §2);
  - the grind needs the waves to be survivable for a while (§3, no Destroyer walls).
- **IMPLEMENTED 2026-10-26** (scripts/kill_doctrine.gd, docs/laserjagd_v2.md "THE KILL DOCTRINE"). On the
  approach to every Laser-class kill (both LASERJAGDs) the flight lead picks a school and calls it on the
  radio, and the flight takes it up once her words are over. An AI lead picks from her class and
  personality and from the situation: a battered wing, a green wing or no chaff pushes her toward the grind,
  while a big herd, a lot of Laser-class or a low tank pushes her toward the strike. A human lead picks on
  the radio wheel (6 > ALL > 0 KILL ORDER). The strike flies NOE runs over the herd and never lands. The
  grind pushes in from a stand-off, low on the jump units, and steps back from the big ones. The lead's call
  is answered by a wingmate's ack. Lounge arguments and personality grumbles about the choice are still to
  come.
- **Possible ARCHIVE entry:** "TWO WAYS IN", with this file as its source.
