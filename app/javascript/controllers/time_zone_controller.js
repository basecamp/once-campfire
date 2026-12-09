import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "field" ]
  static values = { current: String }

  connect() {
    const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone

    if (timeZone && timeZone !== this.currentValue) {
      this.fieldTarget.value = timeZone
      this.element.requestSubmit()
    }
  }
}
