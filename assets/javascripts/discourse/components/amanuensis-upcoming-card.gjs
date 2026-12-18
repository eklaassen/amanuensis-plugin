import Component from "@glimmer/component";
import { service } from "@ember/service";
import { i18n } from "discourse-i18n";
import AmanuensisIcon from "./amanuensis-icon";
import AmanuensisUpcomingRow from "./amanuensis-upcoming-row";

const SKELETON_ROWS = [0, 1, 2];

// Reads the shared service; the connector (or anything else) is responsible
// for calling load(). Renders nothing while idle and on error, so a failed
// request leaves the forum exactly as it was.
export default class AmanuensisUpcomingCard extends Component {
  @service amanuensisUpcomingMeetings;

  get isLoading() {
    return this.amanuensisUpcomingMeetings.status === "loading";
  }

  get isReady() {
    return this.amanuensisUpcomingMeetings.status === "ready";
  }

  get isEmpty() {
    return (
      this.isReady && this.amanuensisUpcomingMeetings.meetings.length === 0
    );
  }

  <template>
    {{#if this.isLoading}}
      <section
        class="amanuensis-upcoming amanuensis-upcoming-skeleton"
        aria-busy="true"
        aria-label={{i18n "amanuensis.upcoming.title"}}
      >
        <span class="sr-only" role="status">{{i18n
            "amanuensis.upcoming.loading"
          }}</span>
        <h2 class="amanuensis-upcoming-header"><AmanuensisIcon
            @name="clock"
            @size={{18}}
          />{{i18n "amanuensis.upcoming.title"}}</h2>
        <ul class="amanuensis-upcoming-list">
          {{#each SKELETON_ROWS}}
            <li class="amanuensis-upcoming-row">
              <div class="amanuensis-upcoming-when">
                <span
                  class="amanuensis-upcoming-bar"
                  style="width: 150px"
                ></span>
                <span
                  class="amanuensis-upcoming-bar"
                  style="width: 80px; margin-top: 6px"
                ></span>
              </div>
              <span class="amanuensis-upcoming-bar" style="width: 70%"></span>
              <span class="amanuensis-upcoming-bar" style="width: 84px"></span>
            </li>
          {{/each}}
        </ul>
      </section>
    {{else if this.isReady}}
      <section
        class="amanuensis-upcoming"
        aria-label={{i18n "amanuensis.upcoming.title"}}
      >
        <h2 class="amanuensis-upcoming-header"><AmanuensisIcon
            @name="clock"
            @size={{18}}
          />{{i18n "amanuensis.upcoming.title"}}</h2>
        {{#if this.isEmpty}}
          <p class="amanuensis-upcoming-empty">{{i18n
              "amanuensis.upcoming.empty"
            }}</p>
        {{else}}
          <ul class="amanuensis-upcoming-list">
            {{#each this.amanuensisUpcomingMeetings.meetings as |meeting|}}
              <AmanuensisUpcomingRow @meeting={{meeting}} />
            {{/each}}
          </ul>
        {{/if}}
      </section>
    {{/if}}
  </template>
}
