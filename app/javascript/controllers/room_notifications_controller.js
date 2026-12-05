import { Controller } from "@hotwired/stimulus"

// A room's notifications have nothing left to say once it's read, whether that was here, in another tab or on another
// device with Campfire open. Close the ones this browser still shows.
export default class extends Controller {
  async close({ detail: { roomId } }) {
    const notifications = await this.#shownNotifications()

    notifications
      .filter(notification => notification.data?.room_id == roomId)
      .forEach(notification => notification.close())
  }

  async #shownNotifications() {
    const registration = await navigator.serviceWorker?.getRegistration(window.location.origin)
    return await registration?.getNotifications?.() ?? []
  }
}
