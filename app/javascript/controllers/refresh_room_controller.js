import { Controller } from "@hotwired/stimulus"
import { get } from "@rails/request.js"
import { cable } from "@hotwired/turbo-rails"
import { pageIsTurboPreview } from "helpers/turbo_helpers"

const OFFLINE_AFTER_DISCONNECTED_TIMEOUT = 5_000
const RECONNECT_AFTER_DISCONNECTED_TIMEOUT = 1_000
const RECONNECT_AFTER_DISCONNECTED_JITTER = 1_000
const REFRESH_AFTER_HIDDEN_TIMEOUT = 60_000
const REFRESH_AGAIN_TIMEOUT = 3_000
const REFRESH_AGAIN_JITTER = 3_000

export default class extends Controller {
  static targets = [ "message" ]
  static values = { loadedAt: Number, url: String, }

  #lastLoadedAt
  #connected = false
  #offlineTimer = null
  #reconnectTimer = null
  #hiddenAt = null
  #missedSince = Infinity
  #refreshTimer = null
  #latestRefresh = null

  async connect() {
    if (!pageIsTurboPreview()) {
      this.#lastLoadedAt = this.loadedAtValue
      this.#channelDisconnected()

      this.channel = await cable.subscribeTo({ channel: "HeartbeatChannel" }, {
        connected: this.#channelConnected.bind(this),
        disconnected: this.#channelDropped.bind(this)
      })
    }
  }

  disconnect() {
    clearTimeout(this.#reconnectTimer)
    clearTimeout(this.#refreshTimer)
    this.channel?.unsubscribe()
  }

  // Only a message that arrives while connected moves where the next refresh starts. One that arrives while
  // disconnected, like the answer to a message sent then, can be newer than others missed meanwhile.
  messageTargetConnected(target) {
    if (this.#connected) {
      this.#lastLoadedAt = Math.max(this.#lastLoadedAt, target.dataset.messageUpdatedAt || 0)
    }
  }

  visibilityChanged() {
    if (document.visibilityState === "visible") {
      if (this.#hiddenForTooLong()) {
        this.#refresh("visibility")
        this.dispatch("visible")
      }
      this.#hiddenAt = null
    } else {
      this.#hiddenAt = Date.now()
    }
  }

  online() {
    // Trigger reconnection attempt whenever the browser comes back
    // from being offline
    this.channel.consumer.connection.monitor.visibilityDidChange()
  }

  #channelConnected() {
    this.#connected = true
    this.#refresh("connection")

    clearTimeout(this.#offlineTimer)
    clearTimeout(this.#reconnectTimer)
    this.dispatch("online", { target: window })
  }

  #channelDisconnected() {
    clearTimeout(this.#offlineTimer)
    this.#offlineTimer = setTimeout(() => {
      this.dispatch("offline", { target: window })
    }, OFFLINE_AFTER_DISCONNECTED_TIMEOUT)

    this.#connected = false
  }

  #channelDropped({ willAttemptReconnect } = {}) {
    this.#channelDisconnected()
    if (willAttemptReconnect) this.#reconnectSoon()
  }

  // Action Cable leaves a dropped connection alone for at least six seconds, so that the clients
  // of a server that went away don't all come back at once. But the server is often still there:
  // it was replaced behind a proxy, or it closed the connection itself, as it does to the members
  // of a room that's deleted. So try once, sooner, each client at a moment of its own. If that
  // fails, Action Cable carries on as it always has.
  #reconnectSoon() {
    clearTimeout(this.#reconnectTimer)
    this.#reconnectTimer = setTimeout(() => {
      this.channel.consumer.connect()
    }, RECONNECT_AFTER_DISCONNECTED_TIMEOUT + Math.random() * RECONNECT_AFTER_DISCONNECTED_JITTER)
  }

  // Until one succeeds, every refresh starts where the first one that failed did, whatever arrived live since. Only the
  // latest counts: one from before the connection dropped again can be answered late, without what was missed since.
  async #refresh(reason) {
    const since = this.#missedSince = Math.min(this.#lastLoadedAt, this.#missedSince)
    const refresh = this.#latestRefresh = Symbol(reason)
    let refreshed = false

    clearTimeout(this.#refreshTimer)

    try {
      const response = await get(this.urlValue, { query: { since: since, shown: this.#shownMessageIds, reason: reason }, responseKind: "turbo-stream" })
      refreshed = response.ok
    } finally {
      if (refresh === this.#latestRefresh) {
        if (refreshed) {
          this.#missedSince = Infinity
        } else if (reason !== "retry") {
          this.#refreshSoon()
        }
      }
    }
  }

  // Once, each client at a moment of its own. If that fails too, it's left to the next connection.
  #refreshSoon() {
    clearTimeout(this.#refreshTimer)

    if (this.element.isConnected) {
      this.#refreshTimer = setTimeout(() => this.#refresh("retry"), REFRESH_AGAIN_TIMEOUT + Math.random() * REFRESH_AGAIN_JITTER)
    }
  }

  // Messages deleted meanwhile are gone from the room, so the refresh can't send them: it's told which ones the page
  // shows, and removes those that are gone.
  get #shownMessageIds() {
    return this.messageTargets.map((message) => message.dataset.messageId).join(",")
  }

  #hiddenForTooLong() {
    return this.#hiddenAt && Date.now() - this.#hiddenAt > REFRESH_AFTER_HIDDEN_TIMEOUT
  }
}
