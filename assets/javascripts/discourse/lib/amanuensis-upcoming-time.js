import moment from "moment";
import { i18n } from "discourse-i18n";

// A meeting is "in progress" from starts_at up to (not including) ends_at,
// unless it was cancelled. Invalid or missing times compare false.
export function isInProgress(meeting, now = moment()) {
  if (meeting.status === "cancelled") {
    return false;
  }

  return (
    now.isSameOrAfter(moment.utc(meeting.starts_at)) &&
    now.isBefore(moment.utc(meeting.ends_at))
  );
}

// "Happening now" while in progress, otherwise "in 2 days" and the like.
export function relativeStart(meeting, now = moment()) {
  return isInProgress(meeting, now)
    ? i18n("amanuensis.upcoming.happening_now")
    : moment.utc(meeting.starts_at).from(now);
}
