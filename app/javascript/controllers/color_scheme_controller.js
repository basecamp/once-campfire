import { Controller } from "@hotwired/stimulus"
import { getCookie, setCookie } from "lib/cookie"

export default class extends Controller {
  connect() {
    this.restore()
  }

  choose({ target: { value } }) {
    setCookie("color_scheme", value)
    this.restore()
  }

  // Turbo keeps <html> from the first page load, so a scheme picked in another tab is picked up from the cookie
  restore() {
    const scheme = getCookie("color_scheme")

    if (scheme === "light" || scheme === "dark") {
      this.element.dataset.colorScheme = scheme
    } else {
      delete this.element.dataset.colorScheme
    }

    this.#updateThemeColors(scheme)
  }

  #updateThemeColors(scheme) {
    for (const meta of document.head.querySelectorAll("meta[name=theme-color]")) {
      meta.media = this.#themeColorMedia(meta.dataset.colorScheme, scheme)
    }
  }

  #themeColorMedia(metaScheme, scheme) {
    if (scheme === "light" || scheme === "dark") {
      if (metaScheme === scheme) {
        return "all"
      } else {
        return "not all"
      }
    } else {
      return `(prefers-color-scheme: ${metaScheme})`
    }
  }
}
