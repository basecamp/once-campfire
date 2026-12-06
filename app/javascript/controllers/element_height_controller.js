import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { property: String }

  #observer

  connect() {
    this.#publish()
    this.#observer = new ResizeObserver(() => this.#publish())
    this.#observer.observe(this.element)
  }

  disconnect() {
    this.#observer.disconnect()
    document.body.style.removeProperty(this.propertyValue)
  }

  #publish() {
    document.body.style.setProperty(this.propertyValue, `${this.element.offsetHeight}px`)
  }
}
