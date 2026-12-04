const EMOJI_MATCHER = /^(\p{Emoji_Presentation}|\p{Extended_Pictographic}|\uFE0F)+$/gu

const SOUND_NAMES = [ "56k", "ballmer", "bell", "bezos", "bueller", "butts", "clowntown", "cottoneyejoe", "crickets", "curb", "dadgummit", "dangerzone", "danielsan", "deeper", "donotwant", "drama", "flawless", "glados", "gogogo", "greatjob", "greyjoy", "guarantee", "heygirl", "honk", "horn", "horror", "inconceivable", "letitgo", "live", "loggins", "makeitso", "noooo", "nyan", "ohmy", "ohyeah", "pushit", "rimshot", "rollout", "rumble", "sax", "secret", "sexyback", "story", "tada", "tmyk", "totes", "trololo", "trombone", "unix", "vuvuzela", "what", "whoomp", "wups", "yay", "yeah", "yodel" ]

export default class ClientMessage {
  #template

  constructor(template) {
    this.#template = template
  }

  render(clientMessageId, node) {
    const now = new Date()
    const body = this.#contentFromNode(node)

    return this.#createFromTemplate({
      clientMessageId,
      body,
      messageTimestamp: Math.floor(now.getTime()),
      messageDatetime: now.toISOString(),
      messageClasses: this.#messageClassesFromNode(node),
    })
  }

  update(clientMessageId, body) {
    const element = this.#findWithId(clientMessageId).querySelector(".message__body-content")

    if (element) {
      element.innerHTML = body
    }
  }

  failed(clientMessageId, retry) {
    const element = this.#findWithId(clientMessageId)

    if (element) {
      element.classList.add("message--failed")
      element.querySelector(".message__body").append(this.#retryButton(element, retry))
    }
  }

  #retryButton(element, retry) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "btn txt-small message__retry-btn"
    button.innerHTML = `<span>Not sent. Try again</span>`

    button.addEventListener("click", () => {
      element.classList.remove("message--failed")
      button.remove()
      retry()
    }, { once: true })

    return button
  }

  #findWithId(clientMessageId) {
    return document.querySelector(`#message_${clientMessageId}`)
  }

  #contentFromNode(node) {
    if (this.#isPlayCommand(node)) {
      return `<span class="pending">Playing ${this.#matchPlayCommand(node)}…</span>`
    } else if (this.#isRichText(node)) {
      return this.#richTextContent(node)
    } else {
      return node
    }
  }

  #messageClassesFromNode(node) {
    if (this.#containsOnlyEmoji(this.#plainTextFromNode(node))) {
      return "message--emoji"
    } else {
      return ""
    }
  }


  #isPlayCommand(node) {
    return this.#matchPlayCommand(node)
  }

  #matchPlayCommand(node) {
    return this.#plainTextFromNode(node)?.match(new RegExp(`^/play (${SOUND_NAMES.join("|")})`))?.[1]
  }

  #plainTextFromNode(node) {
    if (this.#isRichText(node)) {
      return node.toString().trim()
    } else {
      return node
    }
  }

  #isRichText(node) {
    return typeof(node) != "string"
  }

  #richTextContent(node) {
    return `<div class="lexxy-content">${node.value}</div>`
  }


  // One pass, with a function: what was typed goes in as it is, never read as a replacement pattern ($&, $') or as
  // another placeholder.
  #createFromTemplate(data) {
    return this.#template.innerHTML.replace(/\$(\w+)\$/g, (placeholder, key) => Object.hasOwn(data, key) ? data[key] : placeholder)
  }

  #containsOnlyEmoji(text) {
    return text?.match(EMOJI_MATCHER)
  }
}
