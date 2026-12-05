import { Controller } from "@hotwired/stimulus"

// A room's notifications have nothing left to say once it's read, whether that was here, in another tab or on another
// device with Campfire open. Close the ones this browser still shows.
export default class extends Controller {
  async close({ detail: { roomId, at } }) {
    const notifications = await this.#shownNotifications()

    notifications
      .filter(notification => notification.data?.room_id == roomId && !this.#postedSince(notification, at))
      .forEach(notification => notification.close())
  }

  async #shownNotifications() {
    const registration = await navigator.serviceWorker?.getRegistration(window.location.origin)
    return await registration?.getNotifications?.() ?? []
  }

  // A read from another page can arrive after the notification for a message posted since, which is still unread.
  // Opening the room on this page leaves nothing unread, so that read comes without a time.
  #postedSince(notification, at) {
    return at != null && notification.data.at > at
  }
}
