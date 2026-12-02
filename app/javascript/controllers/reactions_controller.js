import { Controller } from "@hotwired/stimulus"

// Reactions are rendered once for everyone and cached with the message, so whether a pill
// is the current user's own is decided here, from the boosters listed on each pill.
export default class extends Controller {
  static targets = [ "reaction" ]

  reactionTargetConnected(reaction) {
    const boosterIds = reaction.dataset.boosterIds.split(" ").map(Number)
    const mine = boosterIds.includes(Current.user?.id)

    reaction.classList.toggle("reaction--mine", mine)
    reaction.querySelector("button")?.setAttribute("aria-pressed", mine)
  }
}
