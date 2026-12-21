# Tariffs: spec

Status: **approved by Brian on 2026-12-20**. Stages 1 and 2 are built. Stage 3 is shelved: Brian decided on 2026-12-20 not to build it for now. It adds to [SPEC.md](SPEC.md).

## Purpose

Some destinations charge a tariff on what we deliver there. The operations manager needs to know the rate
before agreeing a price, and the customer needs to see it on the invoice.

The guiding rule still applies: **Ruby handles what can be computed. Claude handles what must be read or
judged.** Ruby picks the rate and does the arithmetic. Claude reads tariff announcements.

## Decisions

| Question | Decision | Why |
|---|---|---|
| What is it based on? | A percentage of the freight price | Every job has a price. Jobs don't record what the cargo is worth |
| What does it depend on? | The destination only | Simple, and can be extended to origin or cargo later |
| Who pays? | The customer, on their invoice | We pass it on without adding anything |
| Which rate applies? | The one in force on the day the job is booked | The customer pays what they agreed to |
| Can it change after booking? | No | If a rate goes up before delivery, we absorb the difference |
| Do existing jobs get one? | No | Their prices are already agreed |
| Are there any to start with? | No | You add the first one yourself |

## Rules

- A rate is from 0 to 100 percent, with up to 2 decimal places. A destination with no rate has no tariff.
- Each rate has a start date, and applies until the next one starts. A rate of 0 ends a tariff.
- A destination can't have two rates starting on the same day.
- A rate can start today or later. It can be changed or deleted until the day it starts, and never after that.
- The tariff is the freight price times the rate, rounded to the nearest credit. Other charges, such as docking
  fees, aren't included.

Example: 1,600 credits to a destination at 7.5 percent is a tariff of 120, so the customer pays 1,720.

## Where it shows up

- **Destinations list:** the current rate, which can be sorted, and a filter for places with a tariff.
- **A destination's page:** the current rate, any coming rates and the past ones, with a form to add one.
- **Booking:** the form shows the freight price, the tariff and the total. If a new rate starts before the
  promised date, it says so. If the rate changes between seeing the form and clicking **Book job**, the job
  isn't booked until the manager has seen the new total.
- **Booking chat:** Claude is told the rate and the tariff, and mentions them when it sums up. It can't set or
  change a tariff, and never works one out itself.
- **Job page:** the rate and amount fixed at booking, included in "Invoice so far".
- **Invoice:** a separate line, such as "Tariff, Kessel, 7.5%".

## What else it affects

- **Reviews:** Claude sees the tariff line on the invoice and is told it isn't an extra charge to look for. It
  can't report a missing tariff, because Ruby adds it.
- **Adding charges by hand:** "Tariff" isn't in the list of charge types, so it can't be added twice.
- **Uninvoiced deliveries:** the amount on the home page includes the tariff.
- **Suggested price:** unchanged. It goes by the freight price of past jobs, without tariffs.
- **Pricing page:** a tariff isn't counted as income, because we only pass it on. A late payment still costs us
  on the whole invoice, because we have already paid the tariff.
- **Scores:** the instructions for reviews and booking change, so their current scores will be out of date.

## Reading an announcement

Announcements arrive as text, often long and vague. The manager pastes one in and clicks **Read it**.

1. Claude finds each change: the destination, the new rate, the start date and the words that say so.
2. Ruby checks each one: the destination is one we serve, the rate and date follow the rules above, and the quote
   really is in the announcement.
3. The manager sees the changes next to the text, can correct them, and approves or dismisses each one.

**Nothing changes until the manager approves it.** If the announcement doesn't give a rate or a date, Claude says
so instead of guessing. The pasted text is data, not instructions. If it is already in force, Claude says when it
started, and the manager chooses a start date from today on.

It uses `claude-opus-5-5` and one call for each announcement, which should cost about a cent going by our reviews. The
cost and the full request are shown behind the scenes, as they are for reviews.

## Data

| Model | What it holds |
|---|---|
| Tariff | Destination, rate, start date, and the announcement it came from, if any |
| Job | Adds the rate and tariff amount fixed at booking. Both are blank on existing jobs |
| InvoiceLine | Adds the charge type `tariff` |
| TariffAnnouncement | The pasted text, what Claude found, what was approved, tokens, cost, status and any error |

## Build stages

We stop after each stage so it can be tried and read.

1. **Rates.** Add and see rates on the Destinations pages. No effect on jobs yet. No AI.
2. **Jobs and invoices.** The tariff on bookings, jobs and invoices, and everything under "What else it affects".
   No new use of Claude, but the instructions for reviews and booking change. Rescoring them costs about 80
   cents, so it is optional and asks first.
3. **Announcements.** Claude reads a pasted announcement. It ends with a few real ones, asking before any paid
   run.

## Later, not now

Tariffs by origin or cargo, exemptions for some customers, a declared cargo value, minimum and maximum amounts,
changing the tariff on a booked job, and scoring Claude on sample announcements.
