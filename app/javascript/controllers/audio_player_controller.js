import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "audio", "toggleLabel", "name", "time", "download", "downloadLabel", "position" ]
  static values = { name: String, duration: Number, playing: Boolean }

  connect() {
    if (!this.hasAudioTarget) {
      this.#build()
    }
  }

  toggle() {
    if (this.audioTarget.paused) {
      this.audioTarget.play()
    } else {
      this.audioTarget.pause()
    }
  }

  seek() {
    this.audioTarget.currentTime = this.positionTarget.value
    this.showPosition()
  }

  showPlaying() {
    this.playingValue = true
  }

  showPaused() {
    this.playingValue = false
  }

  showPosition() {
    const time = formatTime(this.audioTarget.currentTime)

    this.positionTarget.value = this.audioTarget.currentTime
    this.positionTarget.ariaValueText = time
    this.timeTarget.textContent = time
    this.#showProgress()
  }

  showDuration() {
    if (Number.isFinite(this.audioTarget.duration)) {
      this.durationValue = this.audioTarget.duration
    }
  }

  durationValueChanged() {
    if (this.hasPositionTarget) {
      this.positionTarget.max = this.durationValue
      this.timeTarget.textContent = formatTime(this.audioTarget.currentTime || this.durationValue)
      this.positionTarget.ariaValueText = formatTime(this.audioTarget.currentTime)
      this.#showProgress()
    }
  }

  playingValueChanged() {
    if (this.hasToggleLabelTarget) {
      if (this.playingValue) {
        this.toggleLabelTarget.textContent = `Pause ${this.nameValue}`
      } else {
        this.toggleLabelTarget.textContent = `Play ${this.nameValue}`
      }
    }
  }

  #build() {
    const template = document.getElementById("audio_player_template")
    const browserPlayer = this.element.querySelector("audio")

    if (template && browserPlayer) {
      const player = template.content.cloneNode(true)
      player.querySelector("audio").src = browserPlayer.src

      browserPlayer.replaceWith(player)
      this.nameTarget.textContent = this.nameValue
      this.downloadTarget.href = `${this.audioTarget.src}?disposition=attachment`
      this.downloadLabelTarget.textContent = `Download ${this.nameValue}`
      this.positionTarget.ariaLabel = `Position in ${this.nameValue}`
      this.durationValueChanged()
      this.playingValueChanged()
    }
  }

  #showProgress() {
    let progress = 0

    if (this.durationValue > 0) {
      progress = Math.min(this.audioTarget.currentTime / this.durationValue, 1)
    }

    this.positionTarget.style.setProperty("--progress", `${progress * 100}%`)
  }
}

function formatTime(seconds) {
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor(seconds % 3600 / 60)
  const secs = String(Math.floor(seconds % 60)).padStart(2, "0")

  if (hours > 0) {
    return `${hours}:${String(minutes).padStart(2, "0")}:${secs}`
  } else {
    return `${minutes}:${secs}`
  }
}
