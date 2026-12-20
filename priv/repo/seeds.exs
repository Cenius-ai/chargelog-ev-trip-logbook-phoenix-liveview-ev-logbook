# Seeds for Chargelog.
#
# Run with:
#
#     mix ecto.setup            # create + migrate + seed
#     mix run priv/repo/seeds.exs
#
# The seed is idempotent: re-running it never duplicates a row. Demo
# credentials are documented on the login screen and in the README.

Chargelog.Seeds.run()

IO.puts("Chargelog: demo garage is ready.")
