import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "input", "sizeError", "typeError" ]
  static values = { maxSize: Number, types: Array }

  check() {
    this.sizeErrorTarget.hidden = !this.#tooLarge
    this.typeErrorTarget.hidden = !this.#wrongType
  }

  refuse(event) {
    if (this.#tooLarge || this.#wrongType) {
      event.preventDefault()
      this.check()
    }
  }

  get #file() {
    return this.inputTarget.files[0]
  }

  get #tooLarge() {
    return Boolean(this.#file) && this.#file.size > this.maxSizeValue
  }

  get #wrongType() {
    return Boolean(this.#file) && !this.typesValue.includes(this.#file.type)
  }
}
