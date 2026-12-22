# Booking a job by chat: spec

Status: **approved by Brian on 2026-12-20**. All 3 stages are built. It adds to [SPEC.md](SPEC.md).

## Purpose

Book a job by describing it in a chat. Claude works out the details, asks for what is missing and looks
things up. The operations manager checks the booking and creates the job.

This is the app's first conversation with Claude, and the first time Claude chooses what to look up.

The guiding rule still applies: **Ruby handles what can be computed. Claude handles what must be read or
judged.**

## The page

**Book a job** is a button on the Jobs page. It opens a page with the chat on the left and the booking on
the right. On a phone, the booking goes below the chat.

```
CHAT                                    BOOKING
You:    Echo Base need 40 tons of       Customer   Echo Base
        blaster rifles in 10 days       Seller     ?
        Looking up who sells them...    Item       ?      40 metric tons
Claude: BlasTech sells E-11s and        Route      ?  → Hoth
        A280s, and Baktoid sells        Promised   31 Dec 2026, 17:00
        E-5s. Which would they like?    Pilot      ?
                                        Price      ?
[ Type a message...          ] [Send]              [Book job]
```

- Every field can also be filled in or corrected by hand, with or without the chat.
- **Only the manager's click on Book job creates the job.** Claude has no way to do it.
- The new job is scheduled, gets the next LF number, and opens on its own page.
- Bookings are saved, so the manager can leave and come back. The Jobs page lists unfinished ones, and each
  can be discarded.

## Live updates

- The manager's message appears straight away, and Claude's reply appears as it is written.
- While Claude looks something up, the chat says what, such as "Looking up past jobs...".
- The booking fills in as Claude learns things, and fields that have just changed stand out.
- If a live update is missed, the page catches up by itself within about 10 seconds while it is waiting.
- Each field is saved as soon as it is changed, so Claude always knows what the manager set.
- The form works without live updates, so a problem with Claude never stops a booking.

## Who does what

| | |
|---|---|
| Claude | Understands the messages, works out dates such as "by Friday", asks for what is missing, suggests a pilot and says why |
| Ruby | Runs the searches, checks every value, suggests the price, adds up the cost |
| Manager | Corrects anything, sets the price, books the job |

Claude asks one or two short questions at a time. It never guesses a missing detail, and says so when a
request doesn't make sense.

## What Claude can do

Claude can only use these tools. All but the last only read.

| Tool | What it gives back |
|---|---|
| `find_customers` | Customers matching a name or contact, with home system, outstanding balance and past due amount |
| `find_sellers` | Sellers matching a name or an item, with home system and everything they sell, with unit weights |
| `past_jobs` | A customer's recent jobs: cargo, seller, quantity if known, weight, route, price and whether each was late |
| `pilots` | Active pilots, with ship, license, number of jobs in progress and whether they are flying now. Fewest jobs first, then whoever's last job is due soonest |
| `suggest_price` | Ruby's suggested price for a weight, or an item and quantity, and trip, and how it was reached |
| `update_booking` | Fills in or clears fields on this booking, and returns any problems Ruby found |
| `set_price` | Sets the price to an amount the manager gave in the chat |

Ruby checks whatever these last two are given, as if it had been typed into the form. If a value is wrong,
Claude is told why and can fix it or ask. A field filled in by hand is never changed by Claude unless the
manager asks in the chat.

## Rules for a booking

- The customer and the seller must already be accounts, and can't be the same one. New ones can't be added by chat.
- The cargo is one item from the seller's list. The origin and destination fill in from the two home systems, and can be
  changed. See [ACCOUNTS_SPEC.md](ACCOUNTS_SPEC.md).
- Origin and destination must be different, and be systems we already serve.
- A quantity, such as 500 rifles, is enough. Ruby works out the weight from the item's unit weight and rounds it up to
  whole metric tons. Typing a weight instead clears the quantity, so the two never disagree.
- Weight is a whole number of metric tons, at least 1. Over 400, the heaviest load so far,
  the page shows a warning but allows it.
- The promised time must be in the future. If no time of day is given, it is 17:00. Times are UTC.
- The pilot must be active. They can have several jobs scheduled but carry one at a time, which is
  checked at pickup, not when booking. Workload is shown, not enforced.
- The pilot's license must cover the weight: any weight for heavy freight, up to 250 metric tons for light and secure
  freight, and up to 100 for passenger. The form warns while the booking is being put together, and Ruby refuses to
  book it. Ships have no limits. Matching a license to the kind of cargo is left to judgment.
- The price is a whole number of credits. It starts as the suggestion, and the manager can change it.

## Suggested price

The median price of the 20 past jobs closest in weight, from the last year, rounded to 50 credits.

This was tested on the last 300 jobs, using only jobs promised before each one, and before rounding:

| Method | Jobs it could price | Typical miss | 9 in 10 within |
|---|---|---|---|
| 20 closest in weight, any route | 300 of 300 | 5% | 17% |
| Same route, 5 closest in weight | 207 of 300 | 22% | 67% |

Weight explained nearly all of the price in our data, so past jobs are chosen by weight and not by route. Since
December 2026, the length of the trip then adds to the suggestion or takes off it, as described in
[DISTANCE_SPEC.md](DISTANCE_SPEC.md).

## Data

| Model | What it holds |
|---|---|
| Booking | The fields so far, which were set by hand, status (open, booked, discarded) and the job it became |
| BookingMessage | One message or tool result exactly as sent or received, with tokens, cost, status and any error |

## Cost and limits

- Each message is at least one paid call, plus another each time Claude looks things up. Claude rereads the
  whole conversation every time, so later messages cost more. Prompt caching makes the repeated part cheaper.
- The page shows the cost so far. The first real conversations will tell us what a booking really costs.
- At most 8 calls per message and 30 messages per booking. Nothing is retried automatically.
- If a call fails, the chat says why and offers **Try again**.
- A **behind the scenes** panel shows every call: what was sent, what Claude looked up, tokens, cost and time.

**Pasted text is data, not instructions.** A customer's email pasted into the chat can't make Claude do
anything beyond the tools above, and the manager checks the result.

## Architecture

- **Live pages:** Turbo, from the `turbo-rails` gem, over Action Cable and the Redis we already run. The
  JavaScript comes with the gem and is served by Rails, so there is still no Node and no CDN. It loads only on
  pages that need it.
- **Each message:** saved by the web request, then handled by a Sidekiq job that streams Claude's reply to the
  page. One at a time per booking, so a double click can't send a message twice.
- **The conversation only ever grows.** Claude Opus 5.5 checks that earlier messages, the instructions and the
  tools are unchanged before it reuses its own earlier thinking. So today's date and any edits made by hand
  go in with the next message, never into the instructions.
- **Model:** `claude-opus-5-5`, set in the same place as the others.
- **Tests:** RSpec with WebMock, including streamed replies. Tests never call the real API.

## Build stages

We stop after each stage so it can be tried and read.

1. **The form.** Book a job by hand, with the checks, the suggested price and the list of unfinished bookings.
   No AI.
2. **The chat.** Turbo, Claude and its tools, live replies and the behind-the-scenes panel. It ends with a few
   real bookings, to see how it behaves and what it costs.
3. **Checking Claude.** About 13 sample requests with known answers, including vague ones, a customer we don't
   have, an impossible date and a pasted email with instructions in it. One command runs and scores them.

`docker compose exec app rake claude:score_bookings` has the conversations with Claude and compares each form
with the answer key in `db/seeds/booking_requests.yml`: what was guessed, missed, wrong, or not pointed out to
the manager. It also lists the values Ruby refused. It shows an estimate and asks before it starts, deletes its
bookings afterwards and never creates a job.

## Later, not now

Customers booking for themselves, adding customers by chat, changing or canceling a job by chat, reading an
inbox, and live updates on the review pages, which reload themselves today.
