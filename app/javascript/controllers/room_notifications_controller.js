import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  async close({ detail: { roomId, at } }) {
    if (this.#allowed) {
      const notifications = await this.#shownNotifications()

      notifications
        .filter(notification => notification.data.room_id == roomId && !this.#postedSince(notification, at))
        .forEach(notification => notification.close())
    }
  }

  get #allowed() {
    return navigator.serviceWorker && window.Notification
  }

  async #shownNotifications() {
    const registration = await navigator.serviceWorker.getRegistration(window.location.origin)

    if (registration) {
      return registration.getNotifications()
    } else {
      return []
    }
  }

  #postedSince(notification, at) {
    return at != null && notification.data.at > at
  }
}
