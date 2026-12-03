const OPTIONS = Object.freeze({
  minBarHeight: 2,
  maxCornerRadius: 4,
  verticalPadding: 8,
  volumeBoost: 2.5,
  compressionExponent: 0.8,
  intervalMs: 200,
  baseWidth: 4,
  gap: 2,
  minWidth: 2,
  fftSize: 1024,
  smoothingTimeConstant: 0.3,
  minDecibels: -90,
  maxDecibels: -10
})

export default class AudioVisualizer {
  #canvas
  #stream
  #context
  #width
  #height
  #audioContext
  #analyser
  #samples
  #bars = []
  #lastSampleTime = 0
  #animationFrame

  constructor(canvas, stream) {
    this.#canvas = canvas
    this.#stream = stream
    this.#context = canvas.getContext("2d")
  }

  start() {
    this.#audioContext = new AudioContext()
    this.#analyser = this.#createAnalyser()
    this.#audioContext.createMediaStreamSource(this.#stream).connect(this.#analyser)
    this.#samples = new Uint8Array(this.#analyser.frequencyBinCount)

    this.#draw()
  }

  stop() {
    cancelAnimationFrame(this.#animationFrame)
    this.#audioContext?.close()
    this.#audioContext = null
  }


  #createAnalyser() {
    const analyser = this.#audioContext.createAnalyser()
    analyser.fftSize = OPTIONS.fftSize
    analyser.smoothingTimeConstant = OPTIONS.smoothingTimeConstant
    analyser.minDecibels = OPTIONS.minDecibels
    analyser.maxDecibels = OPTIONS.maxDecibels
    return analyser
  }

  #draw() {
    this.#fitToCanvas()
    this.#sampleVolume()

    const color = getComputedStyle(this.#canvas).color
    const { bars, barWidth } = this.#displayBars

    this.#context.clearRect(0, 0, this.#width, this.#height)
    this.#drawPlaceholders(barWidth, color)
    this.#drawBars(bars, barWidth, color)

    this.#animationFrame = requestAnimationFrame(() => this.#draw())
  }

  #fitToCanvas() {
    const { width, height } = this.#canvas.getBoundingClientRect()

    if (width !== this.#width || height !== this.#height) {
      const pixelRatio = window.devicePixelRatio || 1

      this.#canvas.width = width * pixelRatio
      this.#canvas.height = height * pixelRatio
      this.#context.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0)

      this.#width = width
      this.#height = height
    }
  }

  #sampleVolume() {
    const now = performance.now()

    if (now - this.#lastSampleTime >= OPTIONS.intervalMs) {
      this.#analyser.getByteTimeDomainData(this.#samples)

      let sumOfSquares = 0
      for (const sample of this.#samples) {
        const normalized = (sample - 128) / 128
        sumOfSquares += normalized * normalized
      }
      const volume = Math.pow(Math.sqrt(sumOfSquares / this.#samples.length), OPTIONS.compressionExponent)

      this.#bars.push(Math.min(1, volume * OPTIONS.volumeBoost))
      this.#lastSampleTime = now
    }
  }

  #drawPlaceholders(barWidth, color) {
    const width = Math.round(barWidth)
    const radius = Math.min(width / 2, OPTIONS.minBarHeight / 2, OPTIONS.maxCornerRadius)
    const count = Math.floor((this.#width - OPTIONS.gap) / (width + OPTIONS.gap))
    const y = Math.round((this.#height - OPTIONS.minBarHeight) / 2)

    this.#context.fillStyle = color
    this.#context.globalAlpha = 0.3

    for (let i = 0; i < count; i++) {
      const x = Math.round(OPTIONS.gap + i * (width + OPTIONS.gap))
      this.#context.beginPath()
      this.#context.roundRect(x, y, width, OPTIONS.minBarHeight, radius)
      this.#context.fill()
    }

    this.#context.globalAlpha = 1
  }

  #drawBars(bars, barWidth, color) {
    const width = Math.round(barWidth)
    const maxHeight = this.#height - OPTIONS.verticalPadding
    let x = Math.round(OPTIONS.gap)

    this.#context.fillStyle = color

    for (const volume of bars) {
      const rawHeight = Math.round(OPTIONS.minBarHeight + volume * (maxHeight - OPTIONS.minBarHeight))
      const height = rawHeight + rawHeight % 2
      const y = Math.round((this.#height - height) / 2)

      this.#context.beginPath()
      this.#context.roundRect(x, y, width, height, Math.min(width / 2, height / 2, OPTIONS.maxCornerRadius))
      this.#context.fill()

      x += Math.round(width + OPTIONS.gap)
    }
  }

  get #displayBars() {
    const availableWidth = this.#width - OPTIONS.gap
    let barWidth = OPTIONS.baseWidth
    let samplesPerBar = 1

    if (this.#bars.length > Math.floor(availableWidth / (barWidth + OPTIONS.gap))) {
      barWidth = Math.floor(availableWidth / this.#bars.length - OPTIONS.gap)

      if (barWidth < OPTIONS.minWidth) {
        barWidth = OPTIONS.minWidth
        samplesPerBar = this.#samplesPerBarToFit(barWidth)
      }
    }

    const bars = []
    for (let i = 0; i < this.#bars.length; i += samplesPerBar) {
      bars.push(Math.max(...this.#bars.slice(i, i + samplesPerBar)))
    }

    return { bars, barWidth }
  }

  #samplesPerBarToFit(barWidth) {
    const samplesPerSecond = 1000 / OPTIONS.intervalMs
    let seconds = 1

    while (seconds <= 3600 && Math.ceil(this.#bars.length / (seconds * samplesPerSecond)) * (barWidth + OPTIONS.gap) + OPTIONS.gap > this.#width) {
      seconds *= 2
    }

    return seconds * samplesPerSecond
  }
}
