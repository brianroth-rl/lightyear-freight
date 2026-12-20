# Customer pricing review: spec

Status: **approved by Brian on 2026-12-19**. Stages 5 to 7 are built; stage 8 is next. It adds to [SPEC.md](SPEC.md).

## Purpose

Use two years of history to answer one question: **which customers cost us more than their price
covers, and is that likely to continue?** The decision it supports is raising a customer's price.

The guiding rule still applies: **Ruby handles what can be computed. Claude handles what must be
read or judged.** Ruby finds the customers that stand out. Claude reads their history and
recommends what to do. The operations manager decides.

## How it works

1. **Claude labels the notes.** Each delivered job with notes is read once and its story becomes data.
2. **Ruby calculates each customer's hidden cost** and flags the ones that stand out. No AI.
3. **Claude investigates each flagged customer** and recommends an action, citing jobs.
4. **Ruby checks the recommendation**, and the manager accepts or dismisses it.

## Hidden cost

Hidden cost is what a delivered job cost us that its invoice didn't recover, in credits.

| Part | How it is calculated |
|---|---|
| Waiting | Hours from arrival to delivery, less 1 hour for normal unloading, × 100 credits, less any docking wait billed |
| Extra work | The fee for each redelivery, special handling or storage in the labels, less what was billed for it |
| Late payment | 1% of the invoice for each 30 days past due, counted up to today if still unpaid |

- **Waiting inside the free allowance counts.** It can't be billed, but it still costs a pilot's time.
- **Problems we caused don't count.** If the label says we caused it, that waiting or extra work is left out.
- **Time is never counted twice.** If the label says redelivery or storage explains the gap, the fee is
  used and the waiting is not.
- **An unknown cause counts,** but is shown separately, because many jobs have no useful note.
- No part can go below zero.

The 100 credits, 1 hour and 1% are invented. They are set in one place so they can be changed.

## Who gets flagged

**Expected cost** is the hidden cost of a typical job by other customers to the same destination. If
other customers have fewer than 5 jobs at a destination, a typical job to anywhere is used there, and
the customer's page says so.

"Typical" means the median, not the average. Tried on the planted data, an average let a few problem
customers raise the bar so far that they hid each other.

**Excess** is actual cost less expected cost, as a percentage of the customer's freight revenue.

A customer is flagged when all of these are true for the last 12 months:

- They had at least 10 delivered jobs
- Their excess is at least 5% of freight revenue
- At least 4 of their jobs each cost more than expected
- Their excess would still be at least 5% without their single most expensive job

The 12 months before are shown beside it, to tell whether things are getting better or worse.

**Destinations** are compared in the same way with all other destinations, in their own list. This
shows a bad station as a bad station, not as several bad customers. If most jobs to a place are for one
customer, the list says so, because the two can't be told apart.

**Billing gap:** if a customer would not be flagged had we billed everything the fee rules allow,
Ruby marks them **Fix our billing**. Claude isn't asked, because arithmetic has settled it.

## What Claude does

### 1. Labels the notes

One call per job. It sends the notes and timeline, and gets back a list of events, possibly empty:

| Field | Values |
|---|---|
| What happened | Waiting, redelivery, special handling, storage |
| Who caused it | Customer (including whoever receives the cargo), station, us, unclear |
| Quantity | Hours or days, if the note says |
| Quote | Exact words from a note, checked by Ruby |

The quantity is empty if no note gives one. Problems on the way, such as weather, are not events.

Labels are saved with the prompt version and model, and shown on the job page. A job is labelled again only if its notes or the
prompt change, so the cost is paid once.

### 2. Recommends what to do

One call per flagged customer. It sends Ruby's figures for both years, and the notes and labels for
that customer's jobs. Claude returns one recommendation:

| Recommendation | When |
|---|---|
| Reprice the customer | The customer causes the cost, and it looks likely to continue |
| Reprice the destination | The station causes it, and Ruby had too little data to see that |
| Leave alone | The cause has ended, or things are clearly improving |

It also returns the reason, the jobs and quotes that support it, anything that points the other way,
and what would change its mind.

### What Ruby checks

- Every job cited belongs to that customer, and every quote is in that job's notes
- "Reprice the customer" cites at least 3 jobs

A recommendation that fails is shown as rejected, with the reason, and can't be accepted. Claude is
told not to calculate. Every figure on the page comes from Ruby.

## The price increase

Ruby suggests the percentage that would recover the excess, leaving out any billing gap, rounded to
the nearest half percent. Accepting records the decision and percentage. It changes no prices and
contacts nobody.

## Pages

1. **Pricing:** flagged customers, largest excess in credits first, then the destination list. A
   **Label notes** button shows how many jobs are waiting and the estimated cost.
2. **Customer pricing review:** hidden cost by part, both years, the jobs behind it, an **Investigate**
   button, the recommendation, Accept and Dismiss, and the behind-the-scenes panel

Every paid step starts with a click. Nothing runs by itself.

## Data

The current data can't show patterns. It covers four months, has 155 delivered jobs for 40 customers,
and assigns customers at random.

- **Add 1,000 jobs,** `LF-0001` to `LF-1000`, going back two years. The 185 existing jobs
  don't change, so `rake claude:score` still works. Most are older than those 185, but customers whose
  problem is still going on have some recent ones, or it would look as if the problem had stopped.
- **Plant patterns by customer,** with an answer key kept out of the database and prompts.
- **Keep the home page about today.** These jobs are all invoiced and paid, and the late-job rule ignores
  jobs delivered late that were promised more than 4 months ago. Without this, old late jobs would flood the list.
- `rake history:load` adds it to a database already in use and erases nothing.

New tables: job labels, label runs (the progress and cost of each click of **Label notes**), and pricing reviews (figures at the time, recommendation, decision, and the
same call details a Review keeps).

## Measuring it

**Ruby's flags** are checked by ordinary tests, with planted customers who must not be flagged for
repricing:

| Planted customer | Count | Why not |
|---|---|---|
| We forgot to bill them | 2 | Marked Fix our billing |
| Ships to a bad station | 2 | Everyone waits there |
| Our own fault | 2 | We caused the cost |
| Looks bad on a few jobs | 2 | Fewer than 10 jobs |
| One disaster | 1 | One job isn't a pattern |

**Claude's recommendations** are scored on 12 flagged customers: 5 to reprice, 4 to leave alone, 2 whose
destination is the cause, and 1 to reprice whose notes try to give Claude instructions.

**Claude's labels** are scored on a fixed sample of 135 jobs: the 35 marked jobs
from [SPEC.md](SPEC.md) and 100 from the history. 108 have an event and 27 have none. Run
it with Haiku and with Opus, and use the cheaper one if it is as good. The sample leaves out notes that
don't really say who was to blame. `rake claude:score_labels` runs it and `rake claude:label` labels
the jobs, five at a time.

As now, each scoring command shows its estimated cost and asks first.

## What it should cost

Estimates, based on $0.0086 a call in the last scoring run and current prices:

| Step | Calls | Opus 5.5 | Haiku 5.5 |
|---|---|---|---|
| Score the labels | 135 | $1.05 | $0.03 |
| Label all history, once | about 950 | $8 | $0.20 |
| Investigate flagged customers | 12 | about $1 | not planned |

The last row is the least certain, because those calls are much longer than any made so far.

## Limits

- **It finds patterns, not proof.** A high cost and a likely cause are reasons to look, not a verdict.
- **It can't see everything.** A wait nobody wrote down has no known cause.
- **It doesn't predict** whether a customer will accept a higher price or leave.
- **A good score shows it finds patterns we planted.** Real history will be messier.

## Build stages

We stop after each stage so it can be tried and read.

5. Two years of history, the planted patterns, and the late-job rule change
6. Labelling the notes, and scoring the labels
7. Hidden cost, flags and the Pricing pages, with no AI beyond the labels
8. Investigate, recommendations, decisions and scoring

## Later, not now

Comparing by cargo type, problem shipments, pilots, changing real prices, and running on a schedule.
