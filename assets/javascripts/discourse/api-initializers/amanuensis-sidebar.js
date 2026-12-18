import moment from "moment";
import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import {
  hasValidStart,
  isInProgress,
  relativeStart,
} from "../lib/amanuensis-upcoming-time";

function buildLink(BaseCustomSidebarSectionLink, { name, href, title, icon }) {
  return class extends BaseCustomSidebarSectionLink {
    get name() {
      return name;
    }

    get href() {
      return href;
    }

    get title() {
      return title;
    }

    get text() {
      return title;
    }

    get prefixType() {
      return "icon";
    }

    get prefixValue() {
      return icon;
    }
  };
}

// The "next meeting" link is always part of the list; whether it shows is
// decided by getters the sidebar template reads (text, href, classNames), so
// it appears as soon as the shared fetch lands without relying on the
// section's own link list being reactive. With no usable next meeting it
// carries a class that hides its row (see amanuensis.scss).
function buildNextMeetingLink(
  BaseCustomSidebarSectionLink,
  upcoming,
  currentUser
) {
  return class extends BaseCustomSidebarSectionLink {
    get name() {
      return "amanuensis-next-meeting";
    }

    get next() {
      const next = upcoming.status === "ready" ? upcoming.next : null;
      return next?.url && hasValidStart(next) ? next : null;
    }

    get classNames() {
      return this.next ? "" : "amanuensis-sidebar-link-hidden";
    }

    get href() {
      return this.next?.url || "/amanuensis/meetings";
    }

    get text() {
      if (!this.next) {
        return "";
      }

      return isInProgress(this.next)
        ? i18n("amanuensis.sidebar.meeting_now")
        : i18n("amanuensis.sidebar.next_meeting", {
            when: relativeStart(this.next),
          });
    }

    get title() {
      if (!this.next) {
        return "";
      }

      const timezone =
        currentUser.user_option?.timezone || moment.tz.guess() || "UTC";
      const when = moment
        .utc(this.next.starts_at)
        .tz(timezone)
        .format("ddd, MMM D · h:mm A");
      return `${this.next.title || i18n("amanuensis.upcoming.untitled")}\n${when}`;
    }

    get prefixType() {
      return "icon";
    }

    get prefixValue() {
      return "calendar-days";
    }
  };
}

export default apiInitializer((api) => {
  const siteSettings = api.container.lookup("service:site-settings");
  if (!siteSettings.amanuensis_enabled) {
    return;
  }

  // #23 added a full-page-refresh-on-navigation transformer here, back when
  // /amanuensis/* was a plain server-rendered Rails engine and Ember's
  // client-side router would resolve a sidebar click before the request
  // ever reached the server, landing on Ember's own not-found page. Every
  // /amanuensis/* page is a real Ember route now (see
  // amanuensis-route-map.js), so that workaround no longer has anything
  // left to work around -- removed rather than carried forward as an
  // always-matching allowlist.

  const currentUser = api.getCurrentUser();
  if (!currentUser?.can_view_amanuensis) {
    return;
  }

  const upcoming = api.container.lookup("service:amanuensis-upcoming-meetings");
  upcoming.load();

  api.addSidebarSection(
    (BaseCustomSidebarSection, BaseCustomSidebarSectionLink) => {
      const nextMeetingLink = new (buildNextMeetingLink(
        BaseCustomSidebarSectionLink,
        upcoming,
        currentUser
      ))();

      const linkDefs = [
        {
          name: "amanuensis-meetings",
          href: "/amanuensis/meetings",
          title: i18n("amanuensis.sidebar.meetings"),
          icon: "clipboard-list",
        },
        {
          name: "amanuensis-pipeline",
          href: "/amanuensis/pipeline",
          title: i18n("amanuensis.sidebar.pipeline"),
          icon: "list-check",
        },
        {
          name: "amanuensis-outcomes",
          href: "/amanuensis/outcomes",
          title: i18n("amanuensis.sidebar.outcomes"),
          icon: "flag-checkered",
        },
      ];

      if (currentUser.can_write_amanuensis) {
        linkDefs.push({
          name: "amanuensis-upload",
          href: "/amanuensis/uploads/new",
          title: i18n("amanuensis.sidebar.upload"),
          icon: "upload",
        });
      }

      const links = [
        nextMeetingLink,
        ...linkDefs.map(
          (def) => new (buildLink(BaseCustomSidebarSectionLink, def))()
        ),
      ];

      return class extends BaseCustomSidebarSection {
        get name() {
          return "amanuensis";
        }

        get text() {
          return i18n("amanuensis.title");
        }

        get links() {
          return links;
        }
      };
    }
  );
});
