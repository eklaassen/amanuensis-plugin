import { apiInitializer } from "discourse/lib/api";
import AmanuensisAgendaModal from "../components/amanuensis-agenda-modal";
import { agendaLabel } from "../lib/amanuensis-agenda-label";

const ICONS = {
  none: "calendar-plus",
  pending: "calendar-check",
  scheduled: "calendar-days",
};

// The topic footer button that puts a topic on the list of agenda candidates.
export default apiInitializer((api) => {
  const siteSettings = api.container.lookup("service:site-settings");
  const currentUser = api.getCurrentUser();
  if (!siteSettings.amanuensis_enabled || !currentUser?.can_write_amanuensis) {
    return;
  }

  const flags = api.container.lookup("service:amanuensis-agenda-flag");
  api.onAppEvent("page:topic-loaded", (topic) => flags.load(topic));

  const flagFor = (context) => flags.stateFor(context.topic.id);
  const labelFor = (context) => {
    const flag = flagFor(context);
    return flag && agendaLabel(flag, currentUser);
  };

  api.registerTopicFooterButton({
    id: "amanuensis-agenda",
    // Below every core button, so it sits last in the row.
    priority: 1,
    classNames: ["amanuensis-agenda-button"],
    dependentKeys: ["topic.id", "topic.isPrivateMessage"],

    icon() {
      return ICONS[flagFor(this)?.state];
    },

    translatedLabel() {
      return labelFor(this);
    },

    translatedTitle() {
      return labelFor(this);
    },

    translatedAriaLabel() {
      return labelFor(this);
    },

    displayed() {
      return !this.topic.isPrivateMessage && Boolean(flagFor(this));
    },

    disabled() {
      return flagFor(this)?.state === "scheduled";
    },

    // Phones hide footer labels, so like core's Flag and Defer it moves into
    // the overflow sheet there.
    dropdown() {
      return this.site.mobileView;
    },

    action() {
      api.container.lookup("service:modal").show(AmanuensisAgendaModal, {
        model: { topic: this.topic },
      });
    },
  });
});
