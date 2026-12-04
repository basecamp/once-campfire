import { Controller } from "@hotwired/stimulus"

// Waits before each new try. A deploy leaves the app unreachable for a few seconds.
const RETRY_DELAYS = [ 2, 5, 10 ].map(seconds => seconds * 1000)

// Loads a message's picture again when it fails, as one asked for during a deploy does. Each try changes the address,
// so the browser asks the server again rather than reusing the failure it stored, which it would otherwise keep
// showing for as long as the server said to keep the picture.
export default class extends Controller {
  retry({ target }) {
    if (!target.matches?.("img.message__attachment")) return

    const tries = Number(target.dataset.retries ?? 0)

    if (tries < RETRY_DELAYS.length) {
      target.dataset.retries = tries + 1
      setTimeout(() => this.#reload(target, tries + 1), RETRY_DELAYS[tries])
    }
  }

  #reload(image, attempt) {
    if (image.isConnected) {
      const url = new URL(image.src, location.href)
      url.searchParams.set("retry", attempt)
      image.src = url.pathname + url.search
    }
  }
}
