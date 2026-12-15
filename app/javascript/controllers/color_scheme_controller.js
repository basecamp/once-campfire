import { Controller } from "@hotwired/stimulus"
import { getCookie, setCookie } from "lib/cookie"

export default class extends Controller {
  static targets = [ "option" ]

  connect() {
    this.restore()
  }

  choose({ target: { value } }) {
    setCookie("color_scheme", value)
    this.restore()
  }

  // Turbo keeps <html> from the first page load, so a scheme picked in another tab is picked up from the cookie
  restore() {
    const scheme = this.#savedScheme

    if (scheme === "auto") {
      delete this.element.dataset.colorScheme
    } else {
      this.element.dataset.colorScheme = scheme
    }

    this.#updateThemeColors(scheme)
    this.#checkOption(scheme)
  }

  get #savedScheme() {
    const scheme = getCookie("color_scheme")

    if (scheme === "light" || scheme === "dark") {
      return scheme
    } else {
      return "auto"
    }
  }

  #updateThemeColors(scheme) {
    for (const meta of document.head.querySelectorAll("meta[name=theme-color]")) {
      meta.media = this.#themeColorMedia(meta.dataset.colorScheme, scheme)
    }
  }

  #themeColorMedia(metaScheme, scheme) {
    if (scheme === "auto") {
      return `(prefers-color-scheme: ${metaScheme})`
    } else if (metaScheme === scheme) {
      return "all"
    } else {
      return "not all"
    }
  }

  #checkOption(scheme) {
    for (const option of this.optionTargets) {
      option.checked = option.value === scheme
    }
  }
}
