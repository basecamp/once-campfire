import { Controller } from "@hotwired/stimulus"
import { parseHTMLFragment } from "helpers/dom_helpers"
import { nextEventLoopTick } from "helpers/timing_helpers"
import ClientMessage from "models/client_message"
import MessageFormatter, { ThreadStyle } from "models/message_formatter"
import MessagePaginator from "models/message_paginator"
import ScrollManager from "models/scroll_manager"

export default class extends Controller {
  static targets = [ "latest", "message", "body", "messages", "template", "actionsMenuTemplate" ]
  static classes = [ "firstOfDay", "formatted", "me", "mentioned", "threaded" ]
  static values = { pageUrl: String }

  #clientMessage
  #paginator
  #formatter
  #scrollManager
  #heldMessages = []

  // Lifecycle

  initialize() {
    this.#formatter = new MessageFormatter(Current.user.id, {
      firstOfDay: this.firstOfDayClass,
      formatted: this.formattedClass,
      me: this.meClass,
      mentioned: this.mentionedClass,
      threaded: this.threadedClass,
    })
  }

  connect() {
    this.#clientMessage = new ClientMessage(this.templateTarget)
    this.#paginator = new MessagePaginator(this.messagesTarget, this.pageUrlValue, this.#formatter, this.#allContentViewed.bind(this))
    this.#scrollManager = new ScrollManager(this.messagesTarget)

    if (this.#hasSearchResult) {
      this.#highlightSearchResult()
    } else {
      this.#scrollManager.autoscroll(true)
    }

    this.#paginator.monitor()
  }

  disconnect() {
    this.#paginator.disconnect()
  }

  messageTargetConnected(target) {
    this.#reconcilePendingMessage(target)
    this.#formatter.format(target, ThreadStyle.thread)
  }

  bodyTargetConnected(target) {
    this.#formatter.formatBody(target)
  }

  // Actions

  async beforeStreamRender(event) {
    const target = event.detail.newStream.getAttribute("target")

    if (target === this.messagesTarget.id) {
      const render = event.detail.render
      const upToDate = this.#paginator.upToDate

      if (upToDate) {
        // A refresh that missed more than it sends: the rest loads in order as the end of the list comes into view.
        if (event.detail.newStream.hasAttribute("incomplete")) {
          this.#paginator.upToDate = false
          this.latestTarget.hidden = false
        }

        event.detail.render = async (streamElement) => {
          const didScroll = await this.#scrollManager.autoscroll(false, async () => {
            const messageIds = this.#messageIdsIn(streamElement)

            await render(streamElement)
            await nextEventLoopTick()

            this.#positionLastMessage()
            if (this.#paginator.upToDate) this.#positionMessages(messageIds)
            this.#playSoundForLastMessage()
            this.#paginator.trimExcessMessages(true)
          })
          if (!didScroll) {
            this.latestTarget.hidden = false
          }
        }
      } else {
        // The end of the list isn't the latest message, so one appended there would leave a gap above it. It waits
        // until the list has caught up.
        this.#heldMessages.push(event.detail.newStream.templateContent)
        event.detail.render = () => {}
        this.latestTarget.hidden = false
      }
    }
  }

  async returnToLatest() {
    this.latestTarget.hidden = true
    await this.#ensureUpToDate()
    this.#scrollManager.autoscroll(true)
  }

  async editMyLastMessage() {
    const editorEmpty = document.querySelector("#composer lexxy-editor").isBlank

    if (editorEmpty && this.#paginator.upToDate) {
      const message = this.#myLastMessage

      this.#ensureActionsMenu(message?.querySelector(".message__actions details"))
      message?.querySelector(".message__edit-btn")?.click()
    }
  }

  addActionsMenu({ currentTarget }) {
    this.#ensureActionsMenu(currentTarget)
  }


  // Outlet actions

  async insertPendingMessage(clientMessageId, node) {
    await this.#ensureUpToDate()

    return this.#scrollManager.autoscroll(true, async () => {
      const message = this.#clientMessage.render(clientMessageId, node)
      this.messagesTarget.insertAdjacentHTML("beforeend", message)
    })
  }

  updatePendingMessage(clientMessageId, body) {
    this.#clientMessage.update(clientMessageId, body)
  }

  failPendingMessage(clientMessageId) {
    this.#clientMessage.failed(clientMessageId)
  }

  // Callbacks

  #allContentViewed() {
    this.latestTarget.hidden = true
    this.#appendHeldMessages()
  }


  // Internal

  // The composer inserts a pending message client-side using the client_message_id
  // as its DOM id. The server broadcast now renders the real message with a DOM id
  // derived from the record's primary key, so it no longer replaces the pending
  // element by id. Reconcile by matching the server message's client_message_id and
  // dropping our own pending placeholder. Only elements flagged data-pending-message
  // (client-side placeholders, never broadcast) are removed, so a message another
  // member posted reusing this client_message_id can never displace a real one.
  #reconcilePendingMessage(target) {
    const clientMessageId = target.dataset.clientMessageId

    if (target.dataset.messageId && clientMessageId) {
      const selector = `[data-pending-message][data-client-message-id="${CSS.escape(clientMessageId)}"]`

      this.messagesTarget.querySelectorAll(selector).forEach((pending) => {
        if (pending !== target) pending.remove()
      })
    }
  }

  // A message arrives with the button of its menu but, unless it has a file, without
  // the menu: that is the same for every message but for the message's id, so the room
  // carries it once and a message gets its copy the first time the menu is wanted.
  #ensureActionsMenu(details) {
    if (details && !details.querySelector(".message__actions-menu")) {
      const { messageId } = details.closest(".message").dataset
      const menu = this.actionsMenuTemplateTarget.innerHTML.replaceAll("$messageId$", messageId)

      details.append(parseHTMLFragment(menu))
    }
  }

  async #ensureUpToDate() {
    if (!this.#paginator.upToDate) {
      await this.#paginator.resetToLastPage()
      this.#appendHeldMessages()
    }
  }

  // Messages that arrived while the list was catching up, once it has. Only those past its end: the others it fetched on
  // the way, or they sit above the latest page and load on scrolling up.
  #appendHeldMessages() {
    let end = Math.max(0, ...Array.from(this.messagesTarget.children, (element) => this.#sortValue(element)))

    for (const fragment of this.#heldMessages.splice(0)) {
      for (const message of fragment.querySelectorAll(".message")) {
        if (this.#sortValue(message) > end) {
          this.messagesTarget.append(message)
          end = this.#sortValue(message)
        }
      }
    }
  }

  #highlightSearchResult() {
    const highlightId = location.pathname.split("@").pop()
    const highlightMessage = this.messagesTarget.querySelector(`.message[data-message-id="${highlightId}"]`)
    if (highlightMessage) {
      highlightMessage.classList.add("search-highlight")
      highlightMessage.scrollIntoView({ behavior: "instant", block: "center" })
    }

    this.#paginator.upToDate = false
  }

  get #hasSearchResult() {
    return location.pathname.includes("@")
  }

  get #lastMessage() {
    return this.messagesTarget.children[this.messagesTarget.children.length - 1]
  }

  get #myLastMessage() {
    const myMessages = this.messagesTarget.querySelectorAll(`.${this.meClass}`)
    return myMessages[myMessages.length - 1]
  }

  #positionLastMessage() {
    const followingMessage = this.#followingMessage(this.#lastMessage)

    if (followingMessage) {
      followingMessage.before(this.#lastMessage)
    }
  }

  #messageIdsIn(streamElement) {
    return Array.from(streamElement.templateContent.querySelectorAll(".message"), (message) => message.id).filter(Boolean)
  }

  // The refresh after a dropped connection brings what was missed and, again, what came in meanwhile, which Turbo moves
  // to the end with the rest: a message that arrived live since would stay above them all. Only while the list is at
  // its end, as one that's catching up pages on from its last message.
  #positionMessages(ids) {
    for (const id of ids) {
      const message = document.getElementById(id)

      if (message?.parentElement === this.messagesTarget) {
        this.#followingMessage(message)?.before(message)
      }
    }
  }

  #playSoundForLastMessage() {
    const soundTarget = this.#lastMessage.querySelector(".sound")

    if (soundTarget) {
      this.dispatch("play", { target: soundTarget })
    }
  }

  #followingMessage(message) {
    const messageSortValue = this.#sortValue(message)
    let followingMessage = null
    let previousMessage = message.previousElementSibling

    while (messageSortValue < this.#sortValue(previousMessage)) {
      followingMessage = previousMessage
      previousMessage = previousMessage.previousElementSibling;
    }

    return followingMessage
  }

  #sortValue(node) {
    return (node && parseInt(node.dataset.sortValue)) || 0
  }
}
