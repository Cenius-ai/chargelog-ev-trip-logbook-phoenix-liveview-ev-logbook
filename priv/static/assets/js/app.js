// Chargelog browser entry point.
//
// Everything the client does lives here (no inline scripts anywhere in the
// app), and the only dependency is the LiveView client that ships inside the
// phoenix_live_view dependency and is served from this same origin.

import { Socket } from "/vendor/phoenix/phoenix.mjs";
import { LiveSocket } from "/vendor/phoenix_live_view/phoenix_live_view.esm.js";

const csrfToken = document.querySelector("meta[name='csrf-token']")?.getAttribute("content");

const Hooks = {
  // Keeps the telemetry stream pinned to the newest frame.
  Stream: {
    mounted() {
      this.el.scrollTop = 0;
    },
    updated() {
      if (this.el.scrollTop < 24) this.el.scrollTop = 0;
    },
  },
};

const liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken },
  hooks: Hooks,
  // Shows a reconnect notice instead of a silent freeze when the socket drops.
  loaderTimeout: 800,
});

liveSocket.connect();
window.liveSocket = liveSocket;

// Show/hide password toggle on the sign-in form. Works on the plain HTML login
// page (no LiveView involved), so it degrades to nothing without JavaScript.
document.addEventListener("click", (event) => {
  const button = event.target.closest("[data-password-toggle]");
  if (!button) return;

  const field = document.getElementById(button.getAttribute("data-password-toggle"));
  if (!field) return;

  const reveal = field.type === "password";
  field.type = reveal ? "text" : "password";
  button.textContent = reveal ? "Hide" : "Show";
  button.setAttribute("aria-pressed", String(reveal));
  button.setAttribute("aria-label", reveal ? "Hide password" : "Show password");
});
