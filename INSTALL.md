# Install Chargelog

Chargelog is a single Phoenix application with an embedded SQLite database. There
is no database server to install, no cache, no queue and no external service.

## Prerequisites

| Requirement | Version | Notes |
| --- | --- | --- |
| Elixir | 1.17 | OTP 27 |
| Erlang/OTP | 27 | Comes with the Elixir install above |
| A C compiler + `make` | any | Only needed once, to build the bcrypt and SQLite NIFs |

Install those with your platform's package manager (for example
`apt install elixir erlang-dev build-essential` on Debian/Ubuntu, or `brew
install elixir` on macOS). The scripts in this repository never install system
packages and never need `sudo`.

Nothing else: Hex and rebar are fetched by the install script into your home
directory, and every other dependency is a Hex package resolved by `mix`.

## 1. Install dependencies and compile

```bash
sh install.sh
```

This is the whole first step. It runs, in order:

1. `mix local.hex --force` and `mix local.rebar --force` — non-interactive
2. `mix deps.get` — Hex dependencies
3. `mix compile` — the app **and every HEEx template** (templates are
   compile-checked, so a bad template fails here instead of at runtime)
4. `mix ecto.create` + `mix ecto.migrate` — creates `chargelog_dev.db` and the
   schema
5. `mix run priv/repo/seeds.exs` — the demo garage

The script is idempotent and **exits without starting the server**.

## 2. Seed the database

The seed step is also available on its own — it is safe to run any number of
times and never duplicates a row:

```bash
mix run priv/repo/seeds.exs
```

It creates two accounts, three vehicles, roughly 35 drives spread over the last
eight months, about 17 charging sessions, 18 months of battery samples per car,
and one live-state row per vehicle.

> A fresh boot also seeds itself: if the database has no accounts, the app
> creates the schema, migrates and seeds before it starts serving. `install.sh`
> simply does it explicitly.

## 3. Run in development

```bash
mix phx.server
```

Open <http://localhost:4000>. The server binds `0.0.0.0` and honours `PORT`
(default `4000`).

Log in with the demo account shown on the login page:

```
cenius@cenius.ai / cenius
```

`sh start.sh` does the same thing (`MIX_ENV` and `PORT` respected, compiles
first if `_build` is missing).

## 4. Tests

```bash
mix test
```

The suite creates and migrates `chargelog_test.db` itself, needs no network, and
leaves your development database untouched.

## 5. Reset

```bash
mix ecto.reset   # drop + create + migrate + seed
```

## 6. Production notes

- Set `SECRET_KEY_BASE` (`mix phx.gen.secret`) — without it a development value
  is used, which is fine for a local run and wrong for a public one.
- `DATABASE_PATH` defaults to `./chargelog.db`; put it wherever you back up.
- Set `PHX_HOST` to your public hostname so generated URLs and the websocket
  origin allowlist are right.
- Build a release with `MIX_ENV=prod mix release` if you want a self-contained
  artefact; no configuration changes are required for it.
- Remove the demo accounts and demo rows before serving real users.
