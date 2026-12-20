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

## Everyday commands

| To | Run |
|---|---|
| Run the tests | `docker compose run --rm app rspec` |
| Run the linter | `docker compose exec app rubocop` |
| Open a console | `docker compose exec app rails c` |
| Erase everything and seed again | `docker compose exec app rake db:reset` |
| Stop | `docker compose down` |

After changing the Gemfile, run `docker compose up --build -d`.

## Good to know

- **The seeds build the same company every time**, apart from dates, which count back from today.
- **`db/seeds/scenarios.yml` is the answer key** for the problems planted in the data. Reading it
  spoils the fun of finding them.
- **Styling** is Tailwind CSS with daisyUI. The app container rebuilds the CSS when a view changes.
  `app/assets/tailwind/daisyui.mjs` is daisyUI 5.8.3, copied from its GitHub release.
- **Sidekiq is the free edition**, so a job can be lost if the worker crashes while running it.
