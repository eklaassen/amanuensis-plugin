import Component from "@glimmer/component";
import moment from "moment";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import AmanuensisBadge from "./amanuensis-badge";
import AmanuensisLocalTime from "./amanuensis-local-time";

const WHEN_FORMAT = "ddd, MMM D · h:mm A";

// @meeting: { title, starts_at, ends_at, status, has_agenda, url } as
// returned by /amanuensis/api/upcoming-meetings. Times are computed once per
// render (no ticking timer): the service refetches when the data is stale.
export default class AmanuensisUpcomingRow extends Component {
  get cancelled() {
    return this.args.meeting.status === "cancelled";
  }

  get untitled() {
    return !this.args.meeting.title?.trim();
  }

  get title() {
    return this.untitled
      ? i18n("amanuensis.upcoming.untitled")
      : this.args.meeting.title;
  }

  get inProgress() {
    if (this.cancelled) {
      return false;
    }

    const now = moment();
    return (
      now.isSameOrAfter(moment.utc(this.args.meeting.starts_at)) &&
      now.isBefore(moment.utc(this.args.meeting.ends_at))
    );
  }

  get relative() {
    return this.inProgress
      ? i18n("amanuensis.upcoming.happening_now")
      : moment.utc(this.args.meeting.starts_at).fromNow();
  }

  <template>
    <li class="amanuensis-upcoming-row">
      <div class="amanuensis-upcoming-when">
        <span class="amanuensis-upcoming-when-abs"><AmanuensisLocalTime
            @timestamp={{@meeting.starts_at}}
            @format={{WHEN_FORMAT}}
          /></span>
        <span class="amanuensis-upcoming-when-rel">{{this.relative}}</span>
      </div>

      <p
        class="amanuensis-upcoming-title
          {{if this.cancelled 'is-cancelled'}}
          {{if this.untitled 'is-untitled'}}"
      >
        {{#if @meeting.url}}
          <a
            href={{@meeting.url}}
            target="_blank"
            rel="noopener noreferrer"
          ><span
              class="amanuensis-upcoming-title-text"
            >{{this.title}}</span>{{dIcon "up-right-from-square"}}<span
              class="sr-only"
            >
              {{i18n "amanuensis.upcoming.opens_in_new_tab"}}</span></a>
        {{else}}
          <span class="amanuensis-upcoming-title-text">{{this.title}}</span>
        {{/if}}
      </p>

      <div class="amanuensis-upcoming-chips">
        {{#if this.cancelled}}
          <AmanuensisBadge
            @variant="cancelled"
            @label={{i18n "amanuensis.upcoming.cancelled"}}
          />
        {{else}}
          {{#if this.inProgress}}
            <AmanuensisBadge
              @variant="now"
              @label={{i18n "amanuensis.upcoming.now"}}
            />
          {{/if}}
          {{#if @meeting.has_agenda}}
            <AmanuensisBadge
              @variant="agenda"
              @label={{i18n "amanuensis.upcoming.agenda"}}
            />
          {{else}}
            <AmanuensisBadge
              @variant="no-agenda"
              @label={{i18n "amanuensis.upcoming.no_agenda"}}
            />
          {{/if}}
        {{/if}}
      </div>
    </li>
  </template>
}
