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

// A missing starts_at must be checked separately: moment.utc(undefined) is
// "now", which counts as valid.
export function hasValidStart(meeting) {
  return Boolean(meeting.starts_at) && moment.utc(meeting.starts_at).isValid();
}

// "Happening now" while in progress, otherwise "in 2 days" and the like.
// Empty when there is no usable start time, so "Invalid date" never renders.
export function relativeStart(meeting, now = moment()) {
  if (isInProgress(meeting, now)) {
    return i18n("amanuensis.upcoming.happening_now");
  }

  return hasValidStart(meeting) ? moment.utc(meeting.starts_at).from(now) : "";
}
