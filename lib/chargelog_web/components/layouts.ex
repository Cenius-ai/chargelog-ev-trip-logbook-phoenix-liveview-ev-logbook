defmodule ChargelogWeb.Layouts do
  @moduledoc """
  The two shells the app renders into: the authenticated app chrome and the
  public (login/register) page.
  """

  use ChargelogWeb, :html

  embed_templates "layouts/*"

  @nav [
    {"Dashboard", "/", :dashboard},
    {"Drives", "/drives", :drives},
    {"Charging", "/charging", :charging},
    {"Battery", "/battery", :battery},
    {"Live car", "/vehicle", :vehicle}
  ]

  @doc """
  The signed-in shell: brand, real anchor navigation, who is signed in, log out.

  Links are plain anchors so they work before the LiveView socket is up — the
  whole app is reachable with JavaScript disabled.
  """
  attr :flash, :map, required: true
  attr :current_user, :map, required: true
  attr :active, :atom, default: nil
  attr :page_title, :string, default: nil
  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :nav, @nav)

    ~H"""
    <a class="skip-link" href="#main">Skip to content</a>

    <header class="topbar">
      <div class="topbar__inner">
        <a class="brand" href={~p"/"}>
          <span class="brand__mark" aria-hidden="true">◆</span>
          <span class="brand__text">
            <span class="brand__name">Chargelog</span>
            <span class="brand__sub">EV logbook</span>
          </span>
        </a>

        <nav class="nav" aria-label="Main">
          <a
            :for={{label, href, key} <- @nav}
            href={href}
            class={"nav__link #{if key == @active, do: "nav__link--active"}"}
            aria-current={if key == @active, do: "page", else: nil}
          >
            {label}
          </a>
        </nav>

        <div class="topbar__account">
          <span class="who" title={@current_user.email}>
            <span class="who__dot" aria-hidden="true"></span>
            {@current_user.display_name}
          </span>
          <form action={~p"/logout"} method="post" class="logout-form">
            <input type="hidden" name="_method" value="delete" />
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit" class="btn btn--ghost btn--sm">Log out</button>
          </form>
        </div>
      </div>
    </header>

    <main id="main" class="main">
      <div class="container">
        {render_slot(@inner_block)}
      </div>
    </main>

    <footer class="footer">
      <div class="container footer__inner">
        <p class="footer__brand">
          <span aria-hidden="true">◆</span> Chargelog — a self-hosted EV logbook
        </p>
        <p class="footer__note">
          Telemetry is simulated locally. No car API, no account, no data leaves this machine.
        </p>
      </div>
    </footer>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  The public shell used by login and registration: an asymmetric hero on the
  left (the page's one loud moment) and the form card on the right.
  """
  attr :flash, :map, required: true
  attr :page_title, :string, default: nil
  slot :inner_block, required: true

  def auth(assigns) do
    ~H"""
    <div class="public">
      <header class="public__bar">
        <a class="brand" href={~p"/"}>
          <span class="brand__mark" aria-hidden="true">◆</span>
          <span class="brand__text">
            <span class="brand__name">Chargelog</span>
            <span class="brand__sub">EV logbook</span>
          </span>
        </a>
        <p class="public__tag">Drives · Charging · Battery health</p>
      </header>

      <main id="main" class="public__main">
        <div class="auth-grid">
          <section class="auth-hero">
            <p class="eyebrow">Self-hosted · MIT licensed</p>
            <h1 class="hero-title">
              <span class="hero-word">Every</span>
              <span class="hero-word">kilometre,</span>
              <span class="hero-word">logged.</span>
            </h1>
            <p class="hero-lede">
              Chargelog keeps a precise record of your drives, your charging and your
              battery's health over time. It runs on your own machine and needs no car API.
            </p>
            <ul class="hero-list">
              <li>Drives with distance, duration and efficiency in Wh/km</li>
              <li>Charging sessions with kWh added, cost and charger type</li>
              <li>Battery range degradation, month by month</li>
              <li>Live vehicle state, simulated in-process</li>
            </ul>
            <p class="demo-note">
              <span class="demo-note__label">Demo account</span>
              <span class="demo-note__value">cenius@cenius.ai / cenius</span>
            </p>
          </section>

          <section class="auth-card" aria-labelledby="auth-title">
            {render_slot(@inner_block)}
          </section>
        </div>
      </main>

      <div class="marquee" aria-hidden="true">
        <div class="marquee__track">
          <span>
            Distance · Duration · Wh/km · kWh added · Cost per kWh · Range degradation · Live state ·
          </span>
          <span>
            Distance · Duration · Wh/km · kWh added · Cost per kWh · Range degradation · Live state ·
          </span>
        </div>
      </div>

      <.flash_group flash={@flash} />
    </div>
    """
  end
end
