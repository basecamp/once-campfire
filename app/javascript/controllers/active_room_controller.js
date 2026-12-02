import { Controller } from "@hotwired/stimulus"

// Highlights the sidebar row for the room on screen. The sidebar is permanent across page
// visits and cached per user, so the current room can only be known here, in the browser.
export default class extends Controller {
  static targets = [ "room" ]

  connect() {
    this.highlight()
  }

  roomTargetConnected(room) {
    this.#mark(room)
  }

  highlight() {
    this.roomTargets.forEach(room => this.#mark(room))
  }

  #mark(room) {
    const active = room.dataset.roomId == Current.room?.id
    room.classList.toggle("sidebar-item--active", active)
    room.toggleAttribute("aria-current", active)
    if (active) room.setAttribute("aria-current", "page")
  }
}
