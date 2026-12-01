// Redirect hop for QR codes: go.html?e=devfest&src=plakat-mensa
// Counts the scan as a "redirect" event, then replaces the page with the event's
// sign-up page on gdg.community.dev. Same ?e= / ?src= rules as the landing page;
// without ?e= it goes to the next upcoming event.
import { CONFIG } from "./events.config.js";
import { pickEvent } from "./lib/select.js";
import { safeUrl } from "./lib/format.js";
import { track } from "./lib/track.js";

const key = new URLSearchParams(location.search).get("e");
let done = false;

function go(event, mode) {
  if (done) return;
  done = true;
  const url = safeUrl(CONFIG.events[event?.id]?.url || event?.url);
  track("redirect", { event_id: event?.id ?? null, mode });
  document.getElementById("go").href = url;
  location.replace(url);
}

// Fast path: a pinned event with its sign-up link in the config needs no data at all.
const pinned = key && Object.entries(CONFIG.events).find(([id, o]) => id === key || o.slug === key);
if (pinned?.[1].url) {
  go({ id: Number(pinned[0]) }, "pinned");
} else {
  setTimeout(() => go(null, "fallback"), 3000);
  fetch("data/gdg.json")
    .then((r) => r.json())
    .then((d) => {
      const { event, mode } = pickEvent(d.events, key);
      go(event, mode);
    })
    .catch(() => go(null, "fallback"));
}
