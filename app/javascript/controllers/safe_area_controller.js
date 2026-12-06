import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static classes = [ "sideStrip" ]
  static values = { minStripWidth: { type: Number, default: 44 } }

  connect() {
    this.measure()
  }

  measure() {
    const { paddingLeft, paddingRight } = getComputedStyle(this.element)
    const sideStrip = parseFloat(paddingRight) >= this.minStripWidthValue && parseFloat(paddingLeft) === 0

    this.element.classList.toggle(this.sideStripClass, sideStrip)
  }
}
