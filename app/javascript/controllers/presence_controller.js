import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"
import { delay, nextFrame } from "helpers/timing_helpers"

const REFRESH_INTERVAL = 50 * 1000 // 50 seconds

// We delay saying a page is visible again, to ignore glancing at it in passing. Hiding it is said at
// once: a phone suspends an app it has put away within moments, and until the server hears it's gone,
// that phone isn't sent the room's notifications.
const VISIBILITY_CHANGE_DELAY = 5000 // 5 seconds

export default class extends Controller {
  async connect() {
    const params = { channel: "PresenceChannel", room_id: Current.room.id, push_endpoint: await this.#pushEndpoint() }
    // Left while looking the endpoint up: joining now would leave this device present in a room it isn't showing
    if (!this.element.isConnected) return

    this.channel = await cable.subscribeTo(params, {
      connected: this.#websocketConnected,
      disconnected: this.#websocketDisconnected
    })

    await nextFrame()
    this.dispatch("present", { detail: { roomId: Current.room.id } })
  }

  disconnect() {
    this.#stopRefreshTimer()
    this.channel?.unsubscribe()
  }

  visibilityChanged = () => {
    if (this.#isVisible) {
      this.#visible()
    } else {
      this.#hidden()
    }
  }

  // The server counts every new subscription as present, the one made again after a dropped
  // connection included, so a page that is hidden by then has to say it's absent once more.
  #websocketConnected = () => {
    this.connected = true
    this.wasVisible = true
    this.#startRefreshTimer()

    if (!this.#isVisible) this.#hidden()
  }

  #websocketDisconnected = () => {
    this.connected = false
    this.#stopRefreshTimer()
  }

  #visible = async () => {
    await delay(VISIBILITY_CHANGE_DELAY)

    if (this.connected && this.#isVisible && !this.wasVisible) {
      this.channel.send({ action: "present" })
      this.#startRefreshTimer()
      this.wasVisible = true
    }
  }

  #hidden = () => {
    if (this.connected && this.wasVisible && !this.#isVisible) {
      this.#stopRefreshTimer()
      this.channel.send({ action: "absent" })
      this.wasVisible = false
    }
  }

  #startRefreshTimer = () => {
    this.refreshTimer ??= setInterval(this.#refresh, REFRESH_INTERVAL)
  }

  #stopRefreshTimer = () => {
    clearInterval(this.refreshTimer)
    this.refreshTimer = null
  }

  #refresh = () => {
    this.channel.send({ action: "refresh" })
  }

  // The server stops notifying the device that has the room open, and only that one, so this
  // page tells it which device it's on: the endpoint of this browser's push subscription, if any.
  async #pushEndpoint() {
    try {
      const registration = await navigator.serviceWorker?.getRegistration(window.location.origin)
      const subscription = await registration?.pushManager?.getSubscription()
      return subscription?.endpoint
    } catch {
      return undefined
    }
  }

  get #isVisible() {
    return document.visibilityState === "visible"
  }
}
