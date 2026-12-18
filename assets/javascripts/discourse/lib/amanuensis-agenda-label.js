import { i18n } from "discourse-i18n";

// The words for a topic's state, shared by the footer button and its dialog.
// A suggestion has no forum username when someone reopened it in the web app.
export function agendaLabel(flag, currentUser) {
  if (flag.state === "scheduled") {
    return i18n("amanuensis.agenda.scheduled");
  }

  if (flag.state !== "pending") {
    return i18n("amanuensis.agenda.add");
  }

  if (!flag.flaggedByUsername) {
    return i18n("amanuensis.agenda.suggested");
  }

  return flag.flaggedByUsername === currentUser.username
    ? i18n("amanuensis.agenda.suggested_by_you")
    : i18n("amanuensis.agenda.suggested_by", {
        username: flag.flaggedByUsername,
      });
}
