# Simulated activity: spec

Status: **approved by Brian on 2026-12-21**. All three stages are built. It adds to [SPEC.md](SPEC.md).

## Purpose

Today nothing happens unless the manager clicks. This makes the company run by itself: jobs leave, arrive and get paid,
and new ones are booked, so there is always something for the rules, warnings, reminders and reviews to find.

Ruby does all of it, with random numbers. Claude isn't used, so it is free.

## Decisions

| Question | Decision | Why |
|---|---|---|
| How often does it run? | Every hour, and when the worker starts | The same as the rule checks |
| What if the app was off for months? | It replays what it missed, in order, and dates everything when it would have happened | The history has no gap |
| Where is a pilot? | Where they last delivered | They can't start a job somewhere else without flying there |
| How long is an empty flight? | 1 day per 25,000 light-years | The normal speed, without the 2 days we allow for loading and unloading |
| What does 50% mean? | Each pilot is busy about half the time, and empty flights count as busy | It matches the last 6 months, when they were on jobs 51% of the time |
| How far ahead are jobs booked? | Two weeks | Enough to plan with, without a long list |
| Are the manager's own bookings included? | Yes. They fly, arrive and get paid like the rest | Otherwise they would be the only ones standing still |
| Can the manager still record a step? | Yes. The simulation carries on from there | It never undoes anything a person did |
| Can chance give two answers? | No. A job's luck is fixed by its number | Running it twice, or after a crash, changes nothing |
| Do past jobs change? | No | Their impossible hops stay, but nothing depends on them |

## Planned pickups

A job only has a promised time today, so nothing says when it should leave. Every scheduled job gets a **planned pickup**:
the time its pilot can be there, after finishing the job before and flying empty to the origin.

- **The manager's bookings** take the first gap in the pilot's plan that is long enough, or go at the end of it.
- **Changing the pilot** plans the pickup again.
- **A late job** can push back the pilot's next one. The time between jobs usually absorbs it.
- **Early warnings** use the plan: a job is at risk if its planned pickup plus the travel time is after the promised time.

The booking form lists where each pilot will be and how far that is from the origin. The earliest delivery allows for the
chosen pilot. Until a pilot is chosen it works as now. The booking
chat is given the same facts.

### What is checked, and when

Every check counts the pilot's earlier jobs and the empty flight to the origin. The server makes them all, so an old page or the
chat can't get around them.

| When | Refused if | Otherwise |
|---|---|---|
| Filling in a booking | Never, so that fields can be changed in any order | Warns, and gives the earliest delivery for that pilot |
| Booking a job | The pilot can't deliver by the promised time, or it would make one of their other jobs late | The planned pickup is saved on the job |
| Changing a job's pilot | The same | Each pilot is listed with when they could deliver, and those who can't make it can't be chosen |
| Recording a pickup | The pilot couldn't have reached the origin by that time | As now |

- **The pilot's plan is locked** while a job is booked or its pilot changed, so two bookings can't take the same gap.
- **If no pilot can make the promised time,** the page says so and gives the earliest time that any of them could.
- **A job that is already late** can still change pilot, to anybody who would deliver it sooner. Otherwise it would be stuck.
- **These are checks on what somebody does, not on the job itself.** A job that was fine when it was booked may run late, and it
  still has to be possible to save it. Past jobs would fail too.

### The jobs scheduled now

They were made without empty flights, and don't fit. On 22 December, 15 of the 22 couldn't arrive by the promised time, and
the pilots were booked for 89% of the next two weeks.

So the 20 that came with the sample data (LF-1166 to LF-1185) would be **planned again, once**: each keeps its customer, item,
route and price, but may get another pilot and a later promised time. The manager's own two, LF-1186 and LF-1187, stay as they
are. With this much already booked, few or no new jobs are added for the first week or two.

## What happens each hour

1. **Departures.** A job is picked up at its planned time, if its pilot is active and free. Otherwise it waits.
2. **Arrivals and deliveries.** A trip takes 80% to 97% of its travel time. Unloading takes 30 to 80 minutes. Only the delivery is
   recorded: arriving and docking stopped being steps on 22 December 2026.
3. **Payments.** See below.
4. **New jobs.** See below.
5. **Then** the rule checks and payment reminders run, once, on the result.

| Chance | How often | What happens |
|---|---|---|
| Late | 7% | Arrives 4 to 40 hours after the promised time, with a delay on the timeline |
| Extra charge, billed | 6% | A wait or fee, with a note and a charge on the invoice |
| Extra charge, forgotten | 3% | Only the note mentions it, for a review to find |
| Ordinary note | 3 in 4 of the rest | Such as the pilot's thoughts on the food |

- **A late job with lots of time to spare** arrives 4 to 40 hours after it was expected instead, so its pilot isn't held up for
  days. That is when it was promised more than 2 days after it should arrive.
- **When the customer makes the cargo wait,** a new time is agreed at delivery if it is needed, so the job doesn't end up counting as late.

The notes are templates, like those in the sample data. None come from the scoring answer key.

**Payments**
- 9 in 10 invoices are paid from 10 days before the due date to 8 days after it, but never on the day they are issued.
- 1 in 10 is forgotten. It is paid 2 to 7 days after the manager approves a reminder, and not before.
- An invoice that somebody marks as unpaid again isn't paid until another reminder is approved.
- An invoice that should have been paid before the simulation was switched on is paid soon after, if it is no more than 8 days overdue.
- The invoices that are unpaid now follow the same rules, so those more than 8 days overdue wait for a reminder.

**New jobs**
- Whenever a pilot's plan ends less than two weeks from now, another job is added to it.
- Between jobs, a pilot rests for about as long as the last one took, from half to one and a half times. That is what keeps them
  busy half the time. It comes to about 7 new jobs a week for all ten.
- Eight random orders are drawn, and those that start near where the pilot will be are favored: every 10,000 light-years of empty
  flight makes one half as likely. New jobs average about 25,000, compared with 51,000 in the older history.
- Customers, items, weights, prices and who may carry what follow the same rules as the sample data. Jobs are booked by
  quantity, with today's lanes and the system charges of the day they were booked.
- The promised time is the evening of the day after the job should arrive.
- Pilots who are grounded or on leave get no new jobs.

## After a long break

It works from one event to the next, not hour by hour, so two months (about 60 new jobs) should take seconds. Each event is saved as
it goes, so if it is interrupted, the next run carries on.

- Invoices are dated the day of the delivery, and payments the day they were made.
- Reminders aren't prepared for the time away. Afterward, each overdue invoice gets the one that fits how late it is now.
- Forgotten invoices stay unpaid, because nobody approved a reminder.
- **Automatic reviews are skipped** for anything delivered more than 2 hours before the run, so a long break can't set off
  paid reviews.

## Where it shows up

- **Home page:** a line such as "Simulation: ran 12 minutes ago. 1 pickup, 2 deliveries, 1 payment, 1 new job", with a switch.
- **Pilot pages:** where the pilot is or is heading, and their plan for the next two weeks.
- **Job pages:** the planned pickup, and any empty flight before it.
- **Timelines:** simulated steps look like any others.

It starts **switched off**. While it is off, nothing moves. Switching it on again carries on from that moment, and doesn't replay
the time it was off. Only time when the app wasn't running is replayed.

## Stages

1. **Locations and plans.** Planned pickups, empty flights, the checks, the pilot and booking pages, and planning the 20 jobs again (after a
   backup).
2. **The simulation.** Departures, arrivals, notes, invoices, payments and catching up, with the switch.
3. **New jobs.** Keeping pilots about half busy. Then a two-month jump is rehearsed on a copy, and the results are shown to
   Brian before it is switched on for the real database.

No stage needs a paid Claude run. Stage 1 changes what the booking chat is told.

## Tests

- Running it twice, or stopping halfway and starting again, gives exactly the same result.
- One jump of two months gives the same departures, arrivals and payments as running it every hour.
- Each check in the table above refuses what it should, in the form, in the chat and from an old page.
- No pilot is ever in two places, or leaves before they could have got there.
- Over a simulated year, pilots are busy 45% to 55% of the time.
- No paid review starts after a long break.

## Not included

- Customers who cancel
- Pilots going on leave
- Two pilots sharing a job, or a pilot carrying two at once
- Rewriting past jobs to fit the new rules
