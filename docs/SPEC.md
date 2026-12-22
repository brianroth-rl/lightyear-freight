# Lightyear Freight: spec

Status: **approved by Brian on 2026-12-19**. All four stages are built.

## Purpose

A small Rails app for learning how Claude can assist with business logic. It is for one
person's learning, runs only on a local machine, and has no logins.

Guiding rule: **Ruby handles what can be computed. Claude handles what must be read or judged.**

## The business

Lightyear Freight hauls cargo between star systems: 10 pilots, each with a ship, and 40
accounts across 28 systems. Warp drive makes trips take days. All dates use one
"Galactic Standard" calendar, which is the normal Rails calendar. Money is in credits, shown
with the Star Wars credit symbol.

Star systems and pilots come from Star Wars. The pilots are lesser-known characters, so nobody
expects Han Solo to turn up with their moss. The seeds read every name from `db/seeds`.

No two pilots share a name. A pilot's ship is a type of ship, sized to suit the license, and several pilots can
fly the same type. Notes are written for this app, and fill in the pilot, ship and system names from the job they belong to.

The names, cargo and notes are silly. The jobs, rates and invoices behave like a real company's.

The only user is the operations manager, who starts the day asking "What needs my attention?"

## Data

| Model | What it holds |
|---|---|
| Account | A company we deal with, which can buy, sell or both: name, home system, contact, payment terms, and details such as industry, address and size. The customer on a job is an account. See [ACCOUNTS_SPEC.md](ACCOUNTS_SPEC.md) |
| Item | Something an account sells: its name and what one weighs, in kilograms |
| Pilot | Name, ship, status, and details such as call sign, species, license and flight hours |
| Destination | A system we deliver to: name, region, and details such as terrain, main port, and pictures and facts from Wookieepedia. Jobs match it by name |
| SystemCharge | What a star system charges: a tariff, a docking fee or a transit fee, with its amount and the day it starts. See [SYSTEM_CHARGES_SPEC.md](SYSTEM_CHARGES_SPEC.md) |
| Job | Customer, seller, pilot, origin, destination, cargo, mass, quoted price, tariff, docking fee and transit fees fixed at booking, promised and actual times, status |
| JobEvent | Timeline entry: picked up, delayed, delivered, cancelled. Jobs from before 22 December 2026 can also have arrived and docked |
| Note | Free text on a job, from a pilot, a dispatcher or a customer call, or written by the app itself |
| Invoice, InvoiceLine | What was billed, by charge type, and whether it was paid |
| Booking | A job being put together: the details so far, and the job it became |
| BookingMessage | One message in a booking's chat with Claude: what was sent or came back, tokens and cost |
| JobCharge | Something we paid while a job was in progress, such as a bribe or an extra docking fee |
| Issue | A problem found by a rule or by Claude: evidence, amount, status, dismissal reason |
| AutoReview | The review a job gets by itself after delivery: when it is due, and what came of it |
| AutoReviewSetting | Whether automatic reviews are on, and the daily limit. Only one |
| PaymentReminder | A reminder about an overdue invoice, and whether it was sent, dismissed or withdrawn |
| RuleRun | One run of the rules: when, what started it, how many issues opened and how many resolved |
| Review | One run of Claude on one job: prompt version, model, request, response, tokens, cost, status, error |

## Fee rules

These are invented, so Claude can only know them because we tell it.

| Charge | Rule |
|---|---|
| Docking wait | First 2 hours free, then 150 credits per hour, rounded up to a full hour |
| Redelivery | 400 credits when the recipient is absent or refuses a correct delivery |
| Special handling | 250 credits when cargo needs unplanned containment, cooling or making safe |
| Storage | 75 credits per day after the first day, when the customer asks us to hold cargo |
| Bribe | What we paid someone to let the job go ahead, billed at cost |
| Extra docking fee | What a station or port charged us for a dock on top of the system's own docking fee, billed at cost |
| Other fee | Any other fee we had to pay to do the job, such as a toll, billed at cost |

Nothing is billable if Lightyear Freight or its pilot caused the problem.

## Pages

A search box at the top of every page goes straight to a job, invoice, account, pilot or star system if only one matches or the name
or number is exact. Otherwise it lists what it found.

1. **Home:** open issues: jobs at risk first, then the largest amount; issues with no amount follow, oldest first. Clicking a figure at the top shows only those issues
2. **Accounts:** list, and a page with a summary panel above tabs for the items it sells, its purchases (the jobs it pays for) and its invoices
3. **Pilots:** list, and a page with a summary panel above the pilot's jobs
4. **Star systems** (destinations in the code): list, and a page with a summary panel, and tabs for the jobs delivering there, nearby systems and the system charges
5. **Jobs:** list that opens on current jobs (scheduled or in transit), soonest promised first, with a **Book a job** button and any unfinished bookings, and a page with the timeline, notes, invoice and a **Review** button. Until delivery, the
   invoice section shows what will be billed so far. The forms for notes and charges stay closed until needed
6. **Invoices:** list that opens on outstanding invoices, first due first, with the outstanding and past due totals, and a page with the charges, dates and who it is billed to; every mention of an invoice links here.
   It can be marked as paid or unpaid, and charges can be added until it is paid
7. **Issue:** evidence, amount, Accept and Dismiss (with a reason), and the behind-the-scenes panel

A job's page has a button for each step it can take next. Each step asks for a date and time, which
can't be in the future or before the last thing on the timeline, and can save a note too.

| Step | When | What it does | Note |
|---|---|---|---|
| Pick up | Scheduled | Puts the job in transit | Optional |
| Cancel job | Scheduled | Cancels the job | Required |
| Report a delay | In transit | Adds to the timeline, as often as needed | Required |
| Deliver | In transit | Marks the job delivered and creates its invoice | Optional |

A pilot carries one job at a time, so a job can't be picked up while its pilot has another in transit, or at a
time when they were still delivering one. They can have any number scheduled. While a job is scheduled its
pilot can be changed, which puts a note on the job.

A pilot's license limits what they can be given, in metric tons: any weight for heavy freight, 250 for light and secure
freight, and 100 for passenger. This is checked when a job is booked and when its pilot is changed. Jobs booked before the
rule, in December 2026, go ahead as they are.

Steps can't be undone. The invoice is issued the day the step is saved, and is due after the
customer's payment terms. It covers the quoted price, the system charges and any additional charges; finding anything else is
what Review is for.

**Additional charges** are bribes, extra docking fees and other fees we pay on the way. They can be added to a
job's page while it is scheduled or in transit. Each one also puts a note on the job,
which reviews read. On delivery they go on the invoice, which lists them in their own
section with a subtotal. A cancelled job has no invoice, so its charges aren't billed.

The rules run by themselves in the background: every hour, after a pickup, delivery, cancellation, payment,
change of pilot or new invoice charge, and when the Sidekiq worker starts if they haven't run in the last hour. **Run rules** on the
home page runs them straight away. The page shows when they last ran and why, and warns if that was over 2 hours
ago. An open issue whose problem has gone away by the next run, such as an invoice that gets paid, is marked resolved. The rules never change
an issue that was accepted or dismissed, and either decision can be undone by reopening the issue.

**Payment reminders** are prepared every day at 06:00 UTC, and when the Sidekiq worker starts, for invoices that are 1, 14 or 30
days past due. Ruby writes them from templates, firmer each time. An invoice gets only the reminder that fits how late it is, so one that is
already 40 days late gets just the 30-day one, and it is not called a second or final reminder unless an earlier one was sent.
The manager can edit, approve or dismiss each one, or tick several in the list and approve them together. Nothing is emailed: approving records it as sent. A waiting reminder
is withdrawn when the invoice is paid or a later one takes its place. If the invoice total changes, an unedited reminder is rewritten, and
an edited one can't be saved or approved until the manager has seen the new total.

Accepting an issue only marks it accepted. It does not change the invoice.

The navigation bar also links to the Sidekiq admin interface.

## Rule-based issues (no AI)

- Job delivered late, if it was promised in the last 4 months, or undelivered past its promised time
- Job at risk: its pilot can't deliver it by its promised time, counting their other jobs and the flight to the origin
  (see [SIMULATION_SPEC.md](SIMULATION_SPEC.md)), not picked up with less than 3 days until its promised time, picked up with less than 3 days to go
  and not delivered, or not delivered with less than 12 hours to go. Jobs booked since travel times were added use their
  own travel time instead of the 3 days, as described in [DISTANCE_SPEC.md](DISTANCE_SPEC.md). The cutoffs come from replaying past deliveries. The
  warning is resolved when the job is picked up in time or delivered, or once it is late, which is its own issue
- Invoice past its payment terms
- Delivered job with no invoice

## Claude feature: find unbilled charges

1. The manager clicks **Review**. Rails creates a Review and queues a Sidekiq job.
2. The job sends Claude the job, its events, notes, invoice and the fee rules.
3. Claude returns a list of findings, possibly empty. Each has a charge type, a quantity
   (hours, days, credits paid or 1), the note it came from, an exact quote and a short explanation.
4. Ruby checks that the quote really appears in that note, then calculates the amount.
   A finding that fails the check is shown on the review page but does not become an issue.
   Neither does one inside the free allowance, or a second finding of the same charge type.
5. The page refreshes itself until it shows issues, "nothing found" or a clear error.

Reviewing a job again must not duplicate an existing issue, including a dismissed one. A job has at
most one issue per charge type, so a second missed docking wait on the same job would not get its own.

The prompt version is worked out from the prompt and fee rules, so it changes by itself when they do.

**Automatic reviews** do the same an hour after a job is delivered, which leaves time for late notes. They are
off until the manager switches them on, and only cover jobs delivered while they are on. When the hour is up,
Ruby skips the review if they have been switched off, the job has already been reviewed since it was delivered, there are no notes, or
the day's limit has been reached. The page says which. The limit counts automatic reviews started since midnight
UTC, allowing 2 cents for one whose cost isn't known. One unusually long review could still go slightly over it.

**Behind-the-scenes panel:** exact prompt, a summary of Claude's reasoning, raw response, model, tokens, cost and time taken.

**Limits:** Claude only reads what we send it. It cannot change records or contact anyone.
Note text is treated as data, never as instructions.

**Model:** `claude-opus-5-5` to start, set in one place so others can be compared later.

## Claude feature: draft a note

**Draft with Claude**, on the note form and on every step, sends Claude the job, its timeline and
notes, who the note is from and whatever has been typed. The draft goes in the note box and nothing
is saved until the manager saves it. Other features read notes to decide what to bill, so Claude is
told not to invent delays, costs or causes. Whatever was typed is taken as the reason for a delay or
cancellation. Claude also reads the notes already on the job, and has to stay consistent with them.

If nothing was typed, Ruby decides what happened, because a cheerful note every time leaves reviews nothing to find. About
3 times in 10 it is something to bill for, 2 in 10 it is trouble that we can't bill for, and otherwise nothing much. A delay or a
cancellation always has a reason. The events are in `config/draft_events.yml`, and hours and days have to fit the timeline. The form says
what was invented, and Claude gives only the facts, so a review still has to work out whether to bill it.

**Suggest description**, on the invoice's charge form, works the same way. Claude reads the job's notes
and writes one plain line for the customer to see.

Adding a charge to an invoice also puts a note on the job, written by System. Claude never sees these notes in reviews
or drafts, because they say what we did rather than what happened.

## Measuring Claude

The seed data is the same every time and includes an answer key, kept out of the prompt. To keep
it the same, the seeds use a fixed random seed.

- **20 jobs with an unbilled charge**, spread across the four charge types
- **15 traps:** already billed, under the free limit, our own fault, vague grumbling with no
  charge, and one note that tries to give Claude instructions
- **About 150 ordinary jobs** for background

`docker compose exec app rake claude:score` reviews the 35 marked jobs and reports what was
caught, missed and wrongly flagged, plus the cost. It shows the number of calls and asks
before it starts. Results are saved by prompt version so runs can be compared, and
`rake claude:scores` lists them for free. Scoring creates no reviews or issues, so it doesn't
change the home page. It stops after 3 failed calls in a row.

## Architecture

Modelled on lead-ingestion-publication-service.

- **Containers:** `app`, `sidekiq-worker`, `redis` 8.2.13, `mysql` 8.4.13, run by Docker Compose
- **Versions:** Ruby 4.0.10, Rails 8.1, Sidekiq 8.1 (free edition)
- **Ports:** app on 3001, MySQL on 3308, bound to this machine only, so both apps can run at once
- **Config:** `.env` for harmless local defaults; `.env.development`, ignored by Git, for `ANTHROPIC_API_KEY`
- **Pages:** ERB styled with Tailwind CSS 4 and the daisyUI component library, in our own dark Star Wars theme.
  Aurebesh lettering is only decoration: the same words are always there in English, and screen readers skip it.
  No CDN or Node. Pages with something live, such as bookings and drafting a note, use Turbo, from its gem, and small
  scripts of ours. Every page has one that shows the jump to hyperspace while a slow page loads. Tailwind comes from the
  `tailwindcss-rails` gem, and the daisyUI files and the font are kept in this repo. CSS rebuilds inside the `app`
  container, so there is no extra container.
- **Claude:** the official `anthropic` gem, called from small classes in `app/services`:
  one builds the prompt, one makes the call, one checks the answer. The prompt has its own file.
- **Jobs:** Active Job on Sidekiq. The Claude job does not retry itself; the manager clicks Review again.
- **Schedule:** `sidekiq-cron`, with the times in `config/schedule.yml`. Nothing on it calls Claude.
- **Sidekiq admin:** `Sidekiq::Web` mounted in the Rails app at `/sidekiq`. It has no login, like the
  rest of the app, which is safe only because the ports are bound to this machine.
- **Tests:** RSpec, FactoryBot and WebMock. Tests never call the real API.

## Build stages

We stop after each stage so it can be tried and read.

1. Docker setup, Sidekiq admin, data, seeds, and the customer and job pages
2. Rule-based issues and the home page
3. The Review button, Claude, and the behind-the-scenes panel (needs an API key)
4. The scoring command

## Later, not now

Late-job causes, customers at risk, repeat causes, and "ask about the business".

Booking a job by chatting with Claude is in [BOOKING_SPEC.md](BOOKING_SPEC.md).
