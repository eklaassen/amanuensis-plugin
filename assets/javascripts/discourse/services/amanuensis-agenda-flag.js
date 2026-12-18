import { tracked } from "@glimmer/tracking";
import Service, { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";

// Each topic's place on the list of agenda candidates, kept per topic id so one
// topic never shows another's. A topic whose state is unknown has no entry, and
// so no button: offering "Add" for a topic that could not be read would let a
// save erase the note already there.
export default class AmanuensisAgendaFlagService extends Service {
  @service currentUser;
  @service siteSettings;

  @tracked flags = {};

  #inflight = new Map();
  // Bumped on every change made here, so that a read which was already on its
  // way cannot put the old state back.
  #versions = new Map();

  get enabled() {
    return Boolean(
      this.siteSettings.amanuensis_enabled &&
      this.currentUser?.can_write_amanuensis
    );
  }

  stateFor(topicId) {
    return this.flags[topicId];
  }

  load(topic) {
    if (!this.enabled || !topic?.id || topic.isPrivateMessage) {
      return Promise.resolve();
    }

    const id = topic.id;
    if (this.#inflight.has(id)) {
      return this.#inflight.get(id);
    }

    const version = this.#versions.get(id);
    const current = () => this.#versions.get(id) === version;

    const request = ajax(this.#path(id))
      .then((response) => {
        if (current()) {
          this.#store(id, response);
        }
      })
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.error("Amanuensis: could not read the agenda state", error);
        if (current()) {
          this.#store(id, undefined);
        }
      })
      .finally(() => this.#inflight.delete(id));

    this.#inflight.set(id, request);
    return request;
  }

  save(topicId, note) {
    return ajax(this.#path(topicId), { type: "POST", data: { note } }).then(
      (response) => this.#change(topicId, response)
    );
  }

  remove(topicId) {
    return ajax(this.#path(topicId), { type: "DELETE" }).then((response) =>
      this.#change(topicId, response)
    );
  }

  markScheduled(topicId) {
    this.#change(topicId, { state: "scheduled" });
  }

  #path(topicId) {
    return `/amanuensis/api/topics/${topicId}/agenda-flag`;
  }

  #change(topicId, response) {
    this.#versions.set(topicId, (this.#versions.get(topicId) || 0) + 1);
    this.#store(topicId, response);
  }

  #store(topicId, response) {
    this.flags = {
      ...this.flags,
      [topicId]: response && {
        state: response.state,
        note: response.note,
        flaggedByUsername: response.flagged_by_username,
      },
    };
  }
}
