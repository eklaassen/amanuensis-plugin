import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { extractError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import DCharCounter from "discourse/ui-kit/d-char-counter";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import { i18n } from "discourse-i18n";
import { agendaLabel } from "../lib/amanuensis-agenda-label";

const NOTE_MAX_LENGTH = 2000;

export default class AmanuensisAgendaModal extends Component {
  @service amanuensisAgendaFlag;
  @service currentUser;

  @tracked note = "";
  // "save", "remove" or null
  @tracked busy = null;
  // Set when the topic turns out to be on an agenda already.
  @tracked locked = false;
  @tracked error = null;

  constructor() {
    super(...arguments);

    // Read once: what the dialog is for must not change while it is open.
    const flag = this.amanuensisAgendaFlag.stateFor(this.topic.id);
    this.isEdit = flag?.state === "pending";
    this.note = flag?.note ?? "";
    this.suggestedBy = this.isEdit ? agendaLabel(flag, this.currentUser) : null;
  }

  get topic() {
    return this.args.model.topic;
  }

  get title() {
    return this.isEdit
      ? i18n("amanuensis.agenda.edit_title")
      : i18n("amanuensis.agenda.add");
  }

  get saveLabel() {
    if (this.busy === "save") {
      return i18n("amanuensis.agenda.saving");
    }

    return this.isEdit
      ? i18n("amanuensis.agenda.save_note")
      : i18n("amanuensis.agenda.add");
  }

  get disabled() {
    return Boolean(this.busy) || this.locked;
  }

  @action
  updateNote(event) {
    this.note = event.target.value;
  }

  @action
  save() {
    return this.#run("save", () =>
      this.amanuensisAgendaFlag.save(this.topic.id, this.note)
    );
  }

  @action
  remove() {
    return this.#run("remove", () =>
      this.amanuensisAgendaFlag.remove(this.topic.id)
    );
  }

  async #run(kind, change) {
    this.busy = kind;
    this.error = null;

    try {
      await change();
      this.args.closeModal();
    } catch (error) {
      this.error = extractError(error);
      if (error.jqXHR?.status === 409) {
        this.locked = true;
        this.amanuensisAgendaFlag.markScheduled(this.topic.id);
      }
      this.busy = null;
    }
  }

  <template>
    <DModal
      @title={{this.title}}
      @closeModal={{@closeModal}}
      @flash={{this.error}}
      @flashType="error"
      class="amanuensis-agenda-modal"
    >
      <:body>
        <p class="amanuensis-agenda-topic">{{this.topic.title}}</p>

        {{#if this.suggestedBy}}
          <p class="amanuensis-agenda-by">{{this.suggestedBy}}</p>
        {{/if}}

        <label for="amanuensis-agenda-note">
          {{i18n "amanuensis.agenda.note_label"}}
        </label>
        <DCharCounter @value={{this.note}} @max={{NOTE_MAX_LENGTH}}>
          <textarea
            id="amanuensis-agenda-note"
            maxlength={{NOTE_MAX_LENGTH}}
            placeholder={{i18n "amanuensis.agenda.note_placeholder"}}
            disabled={{this.busy}}
            value={{this.note}}
            {{on "input" this.updateNote}}
          ></textarea>
        </DCharCounter>

        {{#if this.topic.category.read_restricted}}
          <p class="amanuensis-agenda-hint">
            {{i18n "amanuensis.agenda.visibility"}}
          </p>
        {{/if}}
      </:body>

      <:footer>
        <DButton
          @action={{this.save}}
          @translatedLabel={{this.saveLabel}}
          @disabled={{this.disabled}}
          class="btn-primary amanuensis-agenda-save"
        />
        <DModalCancel @close={{@closeModal}} />

        {{#if this.isEdit}}
          <DButton
            @action={{this.remove}}
            @label="amanuensis.agenda.remove"
            @disabled={{this.disabled}}
            class="btn-danger amanuensis-agenda-remove"
          />
        {{/if}}
      </:footer>
    </DModal>
  </template>
}
