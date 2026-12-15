import { Controller } from "@hotwired/stimulus"
import AudioVisualizer from "models/audio_visualizer"
import { formatTime } from "helpers/time_helpers"
import fixWebmDuration from "fix-webm-duration"

const MIME_TYPES = [ "audio/mp4", "audio/webm", "audio/ogg" ]
const FILE_EXTENSIONS = { "audio/mp4": "m4a", "audio/webm": "webm", "audio/ogg": "ogg" }

export default class extends Controller {
  static targets = [ "button", "buttonLabel", "visualizer", "duration" ]
  static classes = [ "recording", "failed" ]
  static values = { filename: { type: String, default: "Recording" }, recording: Boolean }

  #recorder
  #recorded
  #starting = false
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
    } else if (!this.#starting) {
      this.start()
    }
  }

  async start() {
    this.#starting = true
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true }).catch(() => null)
    this.#starting = false

    this.element.classList.toggle(this.failedClass, !stream)

    if (stream && this.element.isConnected) {
      this.#begin(stream)
    } else if (stream) {
      this.#release(stream)
    }
  }

  stop() {
    if (this.#recorder?.state === "recording") {
      this.#recorder.stop()
    }

    return this.#recorded
  }

  recordingValueChanged() {
    this.element.classList.toggle(this.recordingClass, this.recordingValue)

    if (this.recordingValue) {
      this.buttonLabelTarget.textContent = "Stop recording"
    } else {
      this.buttonLabelTarget.textContent = "Record a voice note"
    }
  }

  get #browserCanRecord() {
    return Boolean(navigator.mediaDevices?.getUserMedia && window.MediaRecorder)
  }

  #begin(stream) {
    this.#discarded = false
    this.#startedAt = Date.now()
    this.#record(stream)
    this.recordingValue = true
    this.#visualize(stream)
    this.#runClock()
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

    this.#release(stream)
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

  #release(stream) {
    for (const track of stream.getTracks()) {
      track.stop()
    }
  }
}
