# Accounts and arms: spec

Status: **approved by Brian on 2026-12-21**. Stages 1 and 2 are built, and stage 3 is next. It adds to [SPEC.md](SPEC.md).

## Purpose

Cargo is random today: any customer can ship anything, and nothing records who receives it. Lightyear Freight will
specialize in arms. Every job will join a seller, who has a fixed list of items, with the customer who is buying.

Ruby decides what can be paired and who may fly it. Claude helps fill in a booking, and never makes up an account
or an item.

## Decisions

| Question | Decision | Why |
|---|---|---|
| Do we sell the arms? | No. We are still the freight company, and never own the goods | Prices, invoices, tariffs and distances keep working |
| What is an account? | Any company we deal with. One account can buy, sell or both | A company that does both needs only one record |
| What makes it a seller? | Having items on its list. Any account can buy | Nothing to set, and nothing to get out of step |
| Who pays the freight? | The customer | They already have invoices, payment terms and reminders |
| What is an item? | A name on one seller's list, such as "E-11 blaster rifles". It has no price or stock | Simple, and can grow later |
| Can the list be changed in the app? | Not yet. It is loaded from a file, like the lanes | The list is meant to be fixed |
| How many items on a job? | One | A job has one cargo and one weight today |
| Where does a job go? | From the seller's home system to the customer's. Both fill in by themselves and can be changed | Right most of the time |
| Do licenses change? | No. They still limit weight. Permits decide the type of freight | A pilot has only one license, and only one pilot has secure freight |
| What happens to today's jobs? | They are replaced by a fresh history, after a backup | They were written around the old customers and cargo |

## Records

| Record | What it holds |
|---|---|
| Account | What customers hold today: contacts, home system and payment terms. It replaces the customer record |
| Item | The account that sells it, the name, and from stage 4 the freight type. A seller can't list the same name twice |
| Job | As now, with two links to accounts: the customer, who pays, and the seller |

- There is one `Account` model, with no types or subclasses. Seller and customer are parts an account plays on a job,
  so a job still has a `customer`, and code that uses it can mostly stay as it is.
- An account can't be both the seller and the customer on the same job.
- A job keeps its own copy of the item's name as its cargo, so changing the list never alters a job already booked.

## Booking

1. Choose the customer and the seller, in either order.
2. Choose one of that seller's items. Changing the seller clears an item they don't sell.
3. The origin and destination fill in from the two home systems. One set by hand is never changed.
4. The rest works as now: weight, promised time, pilot, price and tariff.

A job can't be booked without a seller, with an item that isn't on their list, or with one account on both sides. If both accounts are in the same
system, one end has to be changed, because a job can't start and end in the same place.

**In the chat,** Claude can look up sellers and their items, and find who sells an item. If several do, it lists them
and asks. It can't add a seller or an item.

## Pages

- **Accounts** replaces **Customers** in the top menu. It is one list, with a filter for accounts that sell.
- **An account's page:** one summary panel, then tabs. **Purchases** (jobs they pay for) and **Invoices** are always
  there. **Items** and **Sales** (jobs shipping from them) appear only if they sell.
- **Jobs, bookings and invoices** name the seller and link to them. The invoice is still billed to the customer.
- **Job tables** can be filtered by seller.

## The sellers

All 12 are real Star Wars makers, and every item comes from their product lists on Wookieepedia. E marks explosives and
R marks restricted, which is our own choice. The rest are general arms. **Please change anything here.**

| Seller | Ships from | Items |
|---|---|---|
| BlasTech Industries | Coruscant | DL-44 heavy blaster pistols; E-11 blaster rifles; A280 blaster rifles; EE-4 carbine rifles; Z-6 rotary blaster cannons (R) |
| Merr-Sonn Munitions | Scarif | Class-A thermal detonators (E); C-25 fragmentation grenades (E); LX-4 proton mines (E); RPS-6 rocket launchers (R); JT-12 jetpacks |
| Czerka Arms | Nal Hutta | Adventurer slugthrower rifles; 6-2Aug2 hunting rifles; VT-33d blaster pistols; ACH-14 combat helmets; ZX miniature flame projectors (R) |
| Golan Arms | Naboo | DF.9 turrets (R); SP.9 mobile artillery (R); FC-1 flechette launchers (R) |
| Arakyd Industries | Mustafar | ST2 concussion missiles (E); Viper probe droids (R); KX-series security droids; LJ-50 concussion rifles; Caltrop-5 chaff guns |
| SoroSuub Corporation | Nevarro | X-30 precision blaster pistols; Force pikes; Hush-98 comlinks; GU-series police droids; Gian heavy patrol speeders |
| Baktoid Armor Workshop | Utapau | B1-series battle droids (R); Armored Assault Tanks (R); Multi-Troop Transports (R); E-5 blaster rifles; Electrostaffs |
| MandalMotors | Mandalore | Buirk'alor-class speeders; Balutar-class swoops; Fang fighters (R) |
| Krupx Munitions | Kessel | MG7-A proton torpedoes (E); Groundshaker 7 sonic grenades (E); MG7-A torpedo launchers (R); MG5 concussion missile launchers (R) |
| Taim & Bak | Ryloth | IX4-B laser cannons (R); KX5 laser cannons (R); AV-7 anti-vehicle cannons (R) |
| Fabritech | Corellia | ANc 2.7 tracking computers; ANq 3.6 sensor computers; ANs-7e forward sensors; Q4-E quadnoculars |
| Aratech Repulsor Company | Lothal | 74-Z speeder bikes; BARC speeders; C-PH patrol speeder bikes; 57-D delivery speeders; 125-Zr repulsor units |

**Where they ship from is mostly our choice.** The wiki puts MandalMotors on Mandalore and Aratech factories on Lothal.
For the others it gives no headquarters, or one that isn't on our map, such as Sullust for SoroSuub.

## The customers

These accounts only buy. There is one for each star system, so every system's page has jobs. All but the three marked
with a star are real Star Wars groups or places.

| System | Customer | System | Customer |
|---|---|---|---|
| Ahch-To | Lanai Caretakers | Kashyyyk | Wookiee Army |
| Alderaan | Alderaan Guard | Kessel | Pyke Syndicate |
| Christophsis | Chaleydonia City Watch * | Lothal | Lothal Resistance Group |
| Corellia | Corellian Security Force | Mandalore | Mandalorian Guard |
| Coruscant | Coruscant Security Force | Mustafar | Klegger Corporation |
| Dagobah | Swamp Survey Expedition * | Naboo | Royal Naboo Security Forces |
| Dathomir | Nightbrothers | Nal Hutta | Hutt Clan |
| Endor | Bright Tree Village | Nevarro | Bounty Hunters' Guild |
| Exegol | Sith Eternal | Ryloth | Free Ryloth Movement |
| Felucia | Commerce Guild | Scarif | Imperial Center of Military Research |
| Hoth | Echo Base | Tatooine | Mos Eisley Police Authority |
| Ilum | Crystal Cave Wardens * | Utapau | Utapauan Security Force |
| Jakku | Niima Outpost Militia | Yavin 4 | Massassi Group |
| Jedha | Guardians of the Whills | Kamino | Kamino Security |

## What comes from Wookieepedia

- **From the wiki:** names, products, and a short description of each account in our own words, with a link to its page.
  Accounts with a logo there show it, straight from the wiki. The others keep the kind of picture customers have now.
- **Made up:** contacts, addresses, payment terms, and who buys from whom. The wiki has no such facts.
- **Eras are mixed.** These groups didn't all exist at the same time, and some were enemies. We deliver to everyone.
- Like the other pictures, this is for personal use only.

## The fresh history

- About the same size as now: two years, close to 1,200 jobs, with a few in transit and scheduled.
- **Pairings make sense.** Each customer buys mostly from two or three sellers. Heavy items get heavy loads.
- **Some sellers buy too.** MandalMotors buys tracking computers from Fabritech, for example, and Baktoid buys
  laser cannons from Taim & Bak. Each is one account, with both purchases and sales.
- **Distance counts.** Trip times and prices follow the lanes, which they don't in today's history.
- **Notes are rewritten** to suit the cargo, still with some dry humor. The planted unbilled charges keep the same fee
  rules, so the reviews can still be scored.
- **The special handling fee** is reworded from "containment, feeding or calming" to "containment, cooling or making
  safe". The amount doesn't change.
- The customers planted to test the old Pricing pages are dropped.

**Replaced:** accounts, jobs, timelines, notes, charges, invoices, reminders, issues, bookings and their chats,
reviews, and scoring runs. **Kept:** pilots, star systems, lanes, tariffs and the automatic review settings.

The database is backed up first, to `tmp/backups`, and the change is rehearsed on a copy.

## Freight types and permits

| Type | Permit needed | Pilots who would have it |
|---|---|---|
| General arms | None | Everyone |
| Explosives | Explosives | Arvel Crynyd, Borvo the Hutt, Panaka, Kare Kun, Rune Haako, Zev Senesca |
| Restricted | Restricted | Arvel Crynyd, Borvo the Hutt, Panaka, Ric Olie, Therm Scissorpunch |

- A pilot can hold any number of permits. Dannl Faytonni and Shara Bey have none, so they carry general arms.
- A pilot needs both the permit for the type and a license that covers the weight. This is checked when a job is booked
  and when its pilot is changed. Pilot lists show who qualifies, in the form and the chat.
- Only Arvel and Borvo can take explosives or restricted freight over 250 metric tons, so the history keeps those rare.
- A job keeps the type it was booked with.

## Stages

1. **Accounts.** Customers become accounts, keeping everything they have. Add the sellers, their items and the Accounts
   pages. Existing jobs don't change.
2. **Booking.** The seller and item in the form and the chat, and on new jobs, their pages and invoices.
3. **Fresh history.** Back up, then replace the old customers and jobs. This is the only stage that deletes anything.
4. **Permits.** Freight types, pilots' permits and the checks.

None of the stages needs a paid Claude run. Stage 2 changes Claude's booking instructions and stage 3 rewrites the test
cases, so the old booking and review scores stop applying. Scoring again is optional, and asked about first.

## Left out

- Prices, stock and orders for the goods themselves
- Several items on one job
- Adding or editing accounts and items in the app
- Rules on which customers may buy what
