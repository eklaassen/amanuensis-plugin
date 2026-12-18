import Component from "@glimmer/component";
import { service } from "@ember/service";
import AmanuensisUpcomingCard from "../../components/amanuensis-upcoming-card";

// Plugin outlet connector: the card sits under the Latest/New nav pills and
// above the topic list. The service decides whether anything is fetched, so
// non-viewers (and a disabled plugin) render and request nothing.
export default class AmanuensisUpcoming extends Component {
  @service amanuensisUpcomingMeetings;

  constructor() {
    super(...arguments);
    this.amanuensisUpcomingMeetings.load();
  }

  <template>
    {{#if this.amanuensisUpcomingMeetings.enabled}}
      <AmanuensisUpcomingCard />
    {{/if}}
  </template>
}
