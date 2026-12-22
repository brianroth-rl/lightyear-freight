# System charges: spec

Status: **approved by Brian on 2026-12-22**. Stage 1 is built; stage 2 is next. It adds to [SPEC.md](SPEC.md), and replaces the rates in
[TARIFF_SPEC.md](TARIFF_SPEC.md).

## Purpose

Star systems charge for more than what is delivered to them. They also charge for docking, and for passing through. The operations
manager needs to know all of it before agreeing a price, and the customer needs to see it on the invoice.

Ruby does all of the arithmetic. Claude only explains the amounts it is given.

## The three charges

| Charge | Who charges it | Amount |
|---|---|---|
| Tariff | The destination | Credits per metric ton, up to 2 decimal places |
| Docking fee | The destination | A fixed number of credits for each delivery |
| Transit fee | Each system the job passes through, without its two ends | A fixed number of credits for each system |

Example: 50 metric tons from Nal Hutta to Naboo, by way of Scarif, Tatooine and Christophsis.

| Line | Working | Credits |
|---|---|---|
| Tariff | 50 tons at 3 credits | 150 |
| Docking fee | Naboo | 80 |
| Transit fees | Scarif 40, Tatooine 25, Christophsis 20 | 85 |
| **Total** | | **315** |

## Decisions

| Question | Decision | Why |
|---|---|---|
| Who pays? | The customer, on top of the price | We pass the charges on without adding anything |
| Which amounts apply? | Those in force on the day the job is booked | The customer pays what they agreed to |
| Can they change after booking? | No | If one goes up before delivery, we absorb the difference |
| Do existing jobs get them? | No | Their prices are already agreed |
| Does the origin charge? | No | Only the destination, as with tariffs today |
| Do empty flights pay transit fees? | No | No customer has ordered them |
| Do routes avoid expensive systems? | No, they stay the shortest | Keeps distance, travel time and price as they are |

## Rules

- Each charge has its own amounts and start dates. An amount applies until the next one of the same kind starts, and 0 ends it.
- An amount can start today or later. It can be changed or deleted until the day it starts, and never after that.
- A system can't have two amounts of the same kind starting on the same day.
- The tariff is the job's mass times the rate, rounded to the nearest credit. Fees are whole credits.
- A job's transit fees go by the route that is fixed when it is booked.

## Where it shows up

- **Star systems list:** a column for each charge, which can be sorted. The tariff filter becomes "has any charge now".
- **A system's page:** the Tariff tab becomes **System charges**, with the current, coming and past amounts, and a form to add one.
- **Booking form:** each charge that applies, the total, and any change that starts before the promised time. If an amount changes
  between seeing the form and clicking **Book job**, the job isn't booked until the manager has seen the new total.
- **Booking chat:** Claude is given each charge and the total, mentions them when it sums up, and never works one out.
- **Job page:** the charges fixed at booking are in the summary, and in "Invoice so far".
- **Invoice:** one line each for the tariff, the docking fee and transit. The transit line names the systems and what each charged.

## What else it affects

- **The existing "Docking fee" charge.** This is what a pilot paid for a dock and we bill at cost. It is renamed **Extra docking fee**, for
  docking costs on top of the system's own fee.
- **Reviews:** Claude is told that the three system charges are added by themselves, so it never reports them as missing. A note about
  paying the normal docking fee isn't billed again. One about an extra docking cost still is.
- **Drafted notes:** the made-up event about paying for a dock is reworded to say that it was extra.
- **Adding charges by hand:** none of the three can be chosen, so they can't be added twice.
- **Uninvoiced deliveries:** the amount on the home page includes them.
- **Suggested price:** unchanged. It goes by the freight price alone.
- **The simulation:** the jobs it books get the charges in force that day, like any other job.
- **Scores:** the instructions for reviews and booking change, so any scores from before are out of date.

## Suggested amounts

Remote or friendly places charge little. Busy hubs, the Hutts and the Sith charge the most. Tariffs are per metric ton.

| System | Tariff | Docking fee | Transit fee |
|---|---|---|---|
| Ahch-To | None | None | None |
| Alderaan | 3 | 100 | 30 |
| Christophsis | 2 | 60 | 20 |
| Corellia | 4 | 120 | 50 |
| Coruscant | 5 | 150 | 60 |
| Dagobah | None | None | None |
| Dathomir | None | 40 | None |
| Endor | None | 30 | None |
| Exegol | 5 | 150 | None |
| Felucia | 1 | 40 | None |
| Hoth | None | 30 | None |
| Ilum | None | 40 | None |
| Jakku | 1 | 30 | 10 |
| Jedha | 2 | 50 | 20 |
| Kamino | 3 | 90 | 20 |
| Kashyyyk | 2 | 60 | 20 |
| Kessel | 3 | 80 | 40 |
| Lothal | 2 | 60 | 20 |
| Mandalore | 4 | 100 | 50 |
| Mustafar | 2 | 60 | 30 |
| Naboo | 3 | 80 | 25 |
| Nal Hutta | 4 | 100 | 75 |
| Nevarro | 1 | 50 | 15 |
| Ryloth | 2 | 50 | 20 |
| Scarif | 3 | 120 | 40 |
| Tatooine | 2 | 50 | 25 |
| Utapau | 2 | 60 | 20 |
| Yavin 4 | None | 30 | None |

On the last 600 jobs these would have averaged 333 credits a job: 142 for the tariff, 76 for docking and 116 for transit, before
rounding. That is 17 percent on top of the freight price, and 35 percent for the job hit hardest.

They are loaded once, after a backup, and start that day. The 10 percent tariff for Utapau, due to start on 1 January 2027, is removed,
because it isn't in credits per metric ton. Utapau gets the amounts above instead.

## Data

| Model | What it holds |
|---|---|
| SystemCharge | Replaces Tariff: the star system, the kind of charge, the amount and its start date |
| Job | The tariff rate and amount, the docking fee, and what each system on the way charges, all fixed at booking |
| InvoiceLine | Adds a charge type for the system's docking fee, and one for transit |

## Build stages

We stop after each stage so it can be tried and read. None of them needs a paid run of Claude.

1. **The charges.** The System charges tab with all three kinds, the list, and tariffs in credits per metric ton, including on bookings.
   The suggested amounts aren't loaded yet.
2. **Bookings and invoices.** Docking and transit fees on bookings, jobs and invoices, and everything under "What else it affects".
   Then the suggested amounts are loaded.

## Later, not now

Charges at the origin, transit fees by mass, exemptions for some customers, avoiding expensive systems, and pilots' empty flights
paying transit fees.
