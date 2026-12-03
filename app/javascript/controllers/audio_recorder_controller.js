import { Controller } from "@hotwired/stimulus"
import AudioVisualizer from "models/audio_visualizer"
import { formatTime } from "helpers/time_helpers"
import fixWebmDuration from "fix-webm-duration"

const MIME_TYPES = [ "audio/mp4", "audio/webm", "audio/ogg" ]
const FILE_EXTENSIONS = { "audio/mp4": "m4a", "audio/webm": "webm", "audio/ogg": "ogg" }

export default class extends Controller {
  static targets = [ "button", "visualizer", "duration" ]
  static classes = [ "recording" ]
  static values = { filename: { type: String, default: "Recording" }, recording: Boolean }

  #recorder
  #recorded
  #startedAt
  #visualizer
  #clock
  #discarded = false

  connect() {
    this.buttonTarget.hidden = !this.#browserCanRecord
  }

  disconnect() {
    this.#discarded = true
    this.stop()
  }

  toggle() {
    if (this.recordingValue) {
      this.stop()
    } else {
      this.start()
    }
  }

  async start() {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true })

    this.#discarded = false
    this.#startedAt = Date.now()
    this.#record(stream)
    this.recordingValue = true
    this.#visualize(stream)
    this.#runClock()
  }

  stop() {
    if (this.#recorder?.state === "recording") {
      this.#recorder.stop()
    }

    return this.#recorded
  }

  recordingValueChanged() {
    this.element.classList.toggle(this.recordingClass, this.recordingValue)
  }

  get #browserCanRecord() {
    return Boolean(navigator.mediaDevices?.getUserMedia && window.MediaRecorder)
  }

  #record(stream) {
    const chunks = []

    this.#recorder = new MediaRecorder(stream, { mimeType: this.#mimeType })
    this.#recorder.ondataavailable = ({ data }) => chunks.push(data)
    this.#recorded = new Promise(resolve => {
      this.#recorder.onstop = () => resolve(this.#finish(stream, chunks))
    })
    this.#recorder.start()
  }

  get #mimeType() {
    return MIME_TYPES.find(type => MediaRecorder.isTypeSupported(type))
  }

  #visualize(stream) {
    this.#visualizer = new AudioVisualizer(this.visualizerTarget, stream)
    this.#visualizer.start()
  }

  #runClock() {
    this.durationTarget.textContent = formatTime(0)
    this.#clock = setInterval(() => {
      this.durationTarget.textContent = formatTime(this.#elapsed / 1000)
    }, 1000)
  }

  get #elapsed() {
    return Date.now() - this.#startedAt
  }

  async #finish(stream, chunks) {
    const elapsed = this.#elapsed

    for (const track of stream.getTracks()) {
      track.stop()
    }

    clearInterval(this.#clock)
    this.#visualizer.stop()
    this.recordingValue = false

    if (!this.#discarded) {
      this.dispatch("recorded", { detail: { files: [ await this.#fileFrom(chunks, elapsed) ] } })
    }
  }

  async #fileFrom(chunks, duration) {
    const type = this.#recorder.mimeType.split(";")[0]
    const blob = await this.#withDuration(new Blob(chunks, { type }), duration)

    return new File([ blob ], `${this.filenameValue}.${FILE_EXTENSIONS[type]}`, { type })
  }

  #withDuration(blob, duration) {
    if (blob.type === "audio/webm") {
      return fixWebmDuration(blob, duration, { logger: false })
    } else {
      return blob
    }
  }
}
