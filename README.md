# Lightyear Freight

A space delivery company, built to learn how Claude can assist with business logic.
[docs/SPEC.md](docs/SPEC.md) explains what it does and the stages it is being built in.

It has no logins, so its ports are only reachable from your own machine. Keep it that way.

## Set up

```
docker compose build
docker compose up -d
docker compose exec app rake db:setup
```

- App: http://localhost:3001
- Sidekiq admin: http://localhost:3001/sidekiq
- MySQL: `127.0.0.1:3308`, with the login in `.env`

### Claude

Reviewing a job needs a Claude API key from https://platform.claude.com, and each review costs a
little money. Put the key in `.env.development`, which Git ignores, then run `docker compose up -d`:

```
ANTHROPIC_API_KEY=your-key-here
```

The instructions Claude gets are in `app/prompts/find_unbilled_charges.md.erb`, the fee rules are in
`app/services/fee_schedule.rb`, and the model is set in `config/initializers/claude.rb`. Restart the
containers after changing the rules or the model: `docker compose restart app sidekiq-worker`.

Claude can also review each job an hour after it is delivered. This is off until you switch it on, with a daily
spending limit, at http://localhost:3001/automatic_reviews. It needs the `sidekiq-worker` container to be running.

### Scoring Claude

```
docker compose exec app rake claude:score
```

This reviews the 35 marked jobs and compares the answers with the answer key. It costs money, so it
shows an estimate and asks before it starts. The report gives away the planted problems.

To improve the prompt: edit `app/prompts/find_unbilled_charges.md.erb`, score again, and compare the
two versions in the list of runs. Claude's answers vary a little, so a difference of one or two jobs
may be luck.

| To | Run |
|---|---|
| Score another model | `docker compose exec app rake claude:score MODEL=claude-haiku-5-5` |
| List earlier runs (free) | `docker compose exec app rake claude:scores` |
| See one run and its prompt (free) | `docker compose exec app rake claude:scores RUN=1` |

`rake db:reset` erases earlier runs too.

### Booking jobs by chat

**Book a job** on the Jobs page opens the chat. Every message costs money, and the page shows how much so
far. The instructions are in `app/prompts/book_job.md.erb`, and what Claude can do is in
`app/services/booking_chat/tools.rb`. The plan is in [docs/BOOKING_SPEC.md](docs/BOOKING_SPEC.md).

| To | Run |
|---|---|
| Score Claude on 13 sample requests | `docker compose exec app rake claude:score_bookings` |
| Score another model | `docker compose exec app rake claude:score_bookings MODEL=claude-sonnet-5-5` |
| List earlier runs (free) | `docker compose exec app rake claude:booking_scores` |
| See one run and its instructions (free) | `docker compose exec app rake claude:booking_scores RUN=1` |

## Everyday commands

| To | Run |
|---|---|
| Run the tests | `docker compose run --rm app rspec` |
| Run the linter | `docker compose exec app rubocop` |
| Open a console | `docker compose exec app rails c` |
| Erase everything and seed again | `docker compose exec app rake db:reset` |
| Stop | `docker compose down` |

After changing the Gemfile, run `docker compose up --build -d`.

To add the sellers and their items to a database from before they existed, run
`docker compose exec app rake db:migrate accounts:load`. To add the destinations and the lanes between them, run
`docker compose exec app rake db:migrate destinations:load`. To fill in pictures and planet facts for destinations
from before those existed, run `docker compose exec app rake db:migrate destinations:profiles`. To give the systems their
suggested charges, starting today, run `docker compose exec app rake db:migrate system_charges:load`.

## Replacing the history

`rake db:setup` builds two years of jobs. To swap the customers and jobs in an existing database for a fresh history,
**back it up first**, then run:

```
docker compose exec -e CONFIRM=replace app rake company:replace
```

This deletes every customer, job, invoice, booking and review. It keeps pilots, star systems, lanes, system charges, sellers and
the automatic review settings.

## Good to know

- **The seeds build the same company every time**, apart from dates, which count back from today.
- **`db/seeds/scenarios.yml` is the answer key** for the problems planted in the data. Reading it
  spoils the fun of finding them.
- **Account pictures** are robots from robohash.dark-gaming.com, which is only sent a number, never a name. A few sellers show
  their logo from Wookieepedia instead.
- **Pilot and destination pictures**, and those logos, are shown straight from Wookieepedia, the Star Wars wiki. They belong to their owners and are
  for personal use only, so replace them before sharing this app.
- All of these pictures need an internet connection.
- **Table filters and sorting** use Ransack. A model's `ransackable_attributes` lists what it allows.
- **Styling** is Tailwind CSS with daisyUI. The app container rebuilds the CSS when a view changes.
  `app/assets/tailwind/daisyui.mjs` is daisyUI 5.8.3, copied from its GitHub release.
- **Scheduled jobs** are in `config/schedule.yml` and run only while `sidekiq-worker` is running. They can be switched
  off in the Cron tab of the Sidekiq admin. After changing the file: `docker compose restart sidekiq-worker`.
  A job taken out of the file has to be deleted in the Cron tab too.
- **Sidekiq is the free edition**, so a job can be lost if the worker crashes while running it.
