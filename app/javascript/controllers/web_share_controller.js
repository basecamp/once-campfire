import { Controller } from "@hotwired/stimulus"

const LABELS = { downloading: "Downloading…", ready: "Ready, tap to share", failed: "Couldn't share this file" }

export default class extends Controller {
  static values = { title: String, text: String, url: String, files: String, filename: String, type: String, state: String, progress: Number }

  #file
  #download
  #label

  initialize() {
    this.#label = this.element.getAttribute("aria-label")
  }

  disconnect() {
    this.#reset()
  }

  filesValueChanged() {
    this.#reset()
    this.element.hidden = !this.#shareable
  }

  progressValueChanged() {
    this.element.style.setProperty("--web-share-progress", this.progressValue)
  }

  stateValueChanged() {
    this.element.ariaBusy = this.stateValue === "downloading"

    if (LABELS[this.stateValue]) {
      this.element.ariaLabel = LABELS[this.stateValue]
    } else if (this.#label) {
      this.element.ariaLabel = this.#label
    } else {
      this.element.removeAttribute("aria-label")
    }
  }

  async share() {
    if (this.filesValue) {
      await this.#shareAttachment()
    } else {
      await this.#shareLink()
    }
  }

  get #shareable() {
    if (this.filesValue) {
      return navigator.canShare?.(this.#data({ files: [ new File([], this.filenameValue, { type: this.typeValue }) ] }))
    } else {
      return navigator.canShare?.(this.#data())
    }
  }

  async #shareAttachment() {
    if (this.stateValue === "ready") {
      await this.#shareFile({ afterDownload: false })
    } else if (this.stateValue !== "downloading" && this.stateValue !== "sharing") {
      await this.#downloadAndShare()
    }
  }

  async #downloadAndShare() {
    this.stateValue = "downloading"

    try {
      this.#file = await this.#downloadFile()
      await this.#shareFile({ afterDownload: true })
    } catch (error) {
      if (error.name !== "AbortError") {
        this.#fail()
      }
    }
  }

  async #downloadFile() {
    this.#download = new AbortController()

    const response = await fetch(this.filesValue, { signal: this.#download.signal })

    if (response.ok) {
      return new File(await this.#readWithProgress(response), this.filenameValue, { type: this.typeValue })
    } else {
      throw new Error(`Download failed with ${response.status}`)
    }
  }

  async #readWithProgress(response) {
    const size = Number(response.headers.get("Content-Length"))
    const reader = response.body.getReader()
    const chunks = []
    let received = 0

    for (let chunk = await reader.read(); !chunk.done; chunk = await reader.read()) {
      chunks.push(chunk.value)
      received += chunk.value.length

      if (size) {
        this.progressValue = Math.min(received / size, 1)
      }
    }

    return chunks
  }

  async #shareFile({ afterDownload }) {
    const file = this.#file
    this.stateValue = "sharing"

    try {
      await navigator.share(this.#data({ files: [ file ] }))

      if (this.#file === file) {
        this.#reset()
      }
    } catch (error) {
      if (this.#file === file) {
        this.#shareRefused(error, { afterDownload })
      }
    }
  }

  // The browser opens the share sheet only within a few seconds of the tap. When the download took longer, the file
  // waits for another tap, unless the menu it's in was closed meanwhile.
  #shareRefused(error, { afterDownload }) {
    if (error.name === "NotAllowedError" && afterDownload && this.#visible) {
      this.stateValue = "ready"
    } else if (error.name === "AbortError" || afterDownload && error.name === "NotAllowedError") {
      this.#reset()
    } else {
      this.#fail()
    }
  }

  get #visible() {
    return this.element.getClientRects().length > 0
  }

  async #shareLink() {
    try {
      await navigator.share(this.#data())
    } catch (error) {
      if (error.name !== "AbortError") {
        throw error
      }
    }
  }

  #data(extra = {}) {
    const data = { title: this.titleValue, text: this.textValue, ...extra }

    if (this.urlValue) {
      data.url = this.urlValue
    }

    return data
  }

  // A frame after the reset, so a failure right after another one shakes the button again
  #fail() {
    this.#reset()
    requestAnimationFrame(() => this.stateValue = "failed")
  }

  #reset() {
    this.#download?.abort()
    this.#download = null
    this.#file = null
    this.stateValue = ""
    this.progressValue = 0
  }
}
