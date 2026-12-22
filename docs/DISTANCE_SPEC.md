# Distances: spec

Status: **approved by Brian on 2026-12-21**. All three stages are built. It adds to [SPEC.md](SPEC.md).

## Purpose

Until now a trip to the next system and a trip across the galaxy have looked the same. The operations manager
should be able to see how far a job goes, whether the promised time is realistic, and what the distance should add
to the price.

Ruby works out every distance, route, time and price. Claude is told the answers and never works one out itself.

## Decisions

| Question | Decision | Why |
|---|---|---|
| How do ships travel? | Only along lanes, from one destination to the next | The map has natural paths, so Exegol to Scarif isn't a direct trip |
| Which route do they take? | The shortest one along the lanes | One clear answer for every trip |
| How long is a lane? | The straight line between its two places on the map | The positions are already saved |
| What is the scale? | The galaxy is 100,000 light-years across, which is 1,480 pixels on the map | The map has no scale of its own |
| How long does a trip take? | 2 days, plus 1 day for every 25,000 light-years | Close to the trip times we have now |
| Are some ships faster? | Not yet. Every ship flies at the same speed | Simple, and can be added later |
| Does distance affect the price? | Yes, through the suggested price, which the manager can still change | Longer trips should cost more |
| Do existing jobs change? | No. They show a distance, but their times, prices and warnings stay as they are | Their prices are agreed, and their trip times never depended on distance |

## The lanes

There are 29 lanes, chosen by eye from the spiral arms on the map. **Please check these.**

- **North:** Coruscant, Corellia, Jakku, Jedha, Ilum, Exegol. Ahch-To is a branch from Jakku.
- **West:** Corellia, Naboo, Utapau, Dagobah, Mustafar, Nevarro, Hoth, Endor.
- **South:** Naboo, Christophsis, Tatooine, Scarif, Nal Hutta, Kessel, Lothal. Ryloth is a branch from Tatooine, and Kamino from Scarif.
- **East:** Coruscant, Alderaan, Kashyyyk, Mandalore, Yavin 4, Felucia, Lothal. Dathomir is a branch from Mandalore.
- **Crossing:** Kashyyyk to Nal Hutta.

Lanes work in both directions. The south and east lines meet, so some trips have a choice of route. The north and
west lines end at Exegol and Endor, so places near them can be a long way apart by lane. Endor to Jakku is 18,300
light-years in a straight line, and 101,600 by lane.

Every destination must be reachable from every other. A test checks this, so a missing lane can't cut one off.

## What it means for real trips

The prices are for 50 metric tons, where the suggested price today is 1,650 credits wherever it goes.

| Trip | By lane, light-years | Straight line | Travel time | Suggested price |
|---|---|---|---|---|
| Corellia to Coruscant | 11,800 | 11,800 | 2.5 days | 1,350 |
| Corellia to Naboo | 27,200 | 27,200 | 3.1 days | 1,500 |
| Tatooine to Kashyyyk | 41,000 | 34,600 | 3.6 days | 1,650 |
| Coruscant to Lothal | 65,800 | 48,300 | 4.6 days | 1,900 |
| Coruscant to Exegol | 69,100 | 29,800 | 4.8 days | 1,950 |
| Exegol to Scarif | 107,800 | 74,700 | 6.3 days | 2,350 |
| Exegol to Endor, the longest | 136,900 | 45,300 | 7.5 days | 2,600 |

Over the last year, half of our jobs were 42,000 light-years or less by these lanes. By this rule the middle one
would take 3.7 days. Past deliveries really took a middle value of 3.8 days from pickup to delivery.

## Rules

### Distance and route

- Distances are shown to the nearest 100 light-years.
- A route lists every stop, including both ends, such as Exegol, Ilum, Jedha, Jakku, Corellia, Coruscant.
- Booking a job fixes its distance, route and travel time on it. Changing a lane later doesn't change that job.
- Jobs booked before this show the distance by today's lanes, and nothing else changes.

### Travel time

- The time runs from pickup to delivery.
- When booking, the form shows the earliest realistic delivery if the job were picked up now. If the promised time is
  sooner, it warns the manager but still lets them book.
- **Early warnings** use the job's own travel time instead of a flat 3 days. A job is at risk when there is less time
  left than the trip takes, or when it was picked up too late to make it. The 12-hour warning stays as it is.
- Jobs booked before this keep the 3-day rule.

### Price

- The suggested price starts from what we charged for about the same weight, as it does now.
- It then adds 10 credits for every 1,000 light-years over 40,000, or takes off 10 for every 1,000 under. 40,000 is about
  our average trip, so an average trip costs the same as today. The result is rounded to the nearest 50 credits.
- Until both the origin and destination are chosen, no distance is counted.
- Once a job has been priced with distance, its distance part is taken out again before it is used as an example for
  later jobs. Otherwise distance would be counted twice.
- It is only a suggestion. A price the manager typed is never changed. The tariff is still a percentage of the final price.

The rate is the same whatever the cargo weighs. Charging by weight as well would be more realistic, but harder to explain.

## Where it shows up

- **Destinations list:** a star map above the table, with every destination and lane drawn from our own data. Each
  place links to its page.
- **A destination's page:** the five nearest places by lane, with distance and travel time.
- **Booking form:** the distance, the route, the travel time, and how much of the suggested price is for distance.
- **Booking chat:** Claude is given the same facts, and mentions it if the promised time is too soon.
- **Job page:** distance and stops, with the route highlighted on a small map. New jobs also show the travel time.
- **Invoice page:** the distance, in the details. The freight line is still a single amount.
- **Jobs table:** a distance column that can be sorted.

## What else it affects

- **Claude:** the booking instructions change in stages 2 and 3, so the booking scores will be out of date.
- **Reviews and note labels:** no change. They look for charges after delivery, and distance isn't one.
- **Pricing page:** no change to how it works.
- **A fresh setup:** the sample jobs keep their random trip times and prices, so it behaves like the data we have now.

## Data

| Record | What it holds |
|---|---|
| Lane | The two destinations it joins. Each pair only once, in either order |
| Job, new fields | Distance, route, travel time and the distance part of the suggested price, all fixed at booking |

The lanes are listed in `db/seeds/lanes.yml`, next to the destinations. There is no page for editing them.

## Build stages

1. **Lanes and distances:** the lanes, the shortest route, the star map, and distances on every page. Nothing changes
   about how jobs are booked, priced or checked.
2. **Travel time:** the booking warning, the early warnings and the booking chat.
3. **Price:** the distance part of the suggested price, in the form and the chat.

None of the stages needs a paid Claude run. I would ask before trying the chat with the real Claude.

## Later, not now

- Ships with different speeds, so the choice of pilot matters more
- Closing a lane, so that jobs have to go another way
- Where each pilot is now, and how far they are from the next pickup
- A page for editing lanes
