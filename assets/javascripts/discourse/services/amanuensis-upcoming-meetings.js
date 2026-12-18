import { tracked } from "@glimmer/tracking";
import Service, { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";

const LIMIT = 3;
const FRESH_MS = 60 * 1000;

// One shared fetch for the discovery card and the sidebar link. Does nothing
// for anyone who cannot view Amanuensis, so non-viewers never make the
// request. Failures are quiet by design: the widgets hide themselves and the
// forum looks exactly as it did before this existed.
export default class AmanuensisUpcomingMeetingsService extends Service {
  @service currentUser;
  @service siteSettings;

  // "idle" | "loading" | "ready" | "error"
  @tracked status = "idle";
  @tracked meetings = [];

  #loadedAt = 0;
  #inflight = null;

  get enabled() {
    return Boolean(
      this.siteSettings.amanuensis_enabled &&
      this.currentUser?.can_view_amanuensis
    );
  }

  // The first meeting that is not cancelled, which is what the sidebar link
  // points at.
  get next() {
    return this.meetings.find((meeting) => meeting.status !== "cancelled");
  }

  load() {
    if (!this.enabled) {
      return Promise.resolve();
    }

    if (this.#inflight) {
      return this.#inflight;
    }

    const fresh =
      this.status === "ready" && Date.now() - this.#loadedAt < FRESH_MS;
    if (fresh) {
      return Promise.resolve();
    }

    // Keep showing the last good list while refreshing; only the first load
    // (or a retry after an error) shows the skeleton.
    if (this.status !== "ready") {
      this.status = "loading";
    }

    this.#inflight = ajax("/amanuensis/api/upcoming-meetings", {
      data: { limit: LIMIT },
    })
      .then((response) => {
        this.meetings = response.meetings || [];
        this.#loadedAt = Date.now();
        this.status = "ready";
      })
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.error("Amanuensis: could not load upcoming meetings", error);
        this.meetings = [];
        this.status = "error";
      })
      .finally(() => {
        this.#inflight = null;
      });

    return this.#inflight;
  }
}
