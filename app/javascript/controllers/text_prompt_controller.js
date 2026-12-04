import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "input", "menu" ]
  static classes = [ "option", "visible", "above" ]
  static values = { src: String, trigger: String }

  #request
  #texts = new Map()
  #selected

  async filter() {
    if (this.#triggered) {
      await this.#load(this.#query)
    } else {
      this.close()
    }
  }

  navigate(event) {
    if (this.#open) {
      switch (event.key) {
        case "ArrowDown":
          this.#move(event, 1)
          break
        case "ArrowUp":
          this.#move(event, -1)
          break
        case "Enter":
        case "Tab":
          this.#halt(event)
          this.#insert(this.#selected)
          break
        case "Escape":
          this.#halt(event)
          this.close()
          break
      }
    }
  }

  pick(event) {
    event.preventDefault()
    this.#insert(event.currentTarget)
  }

  close() {
    this.#request?.abort()
    this.menuTarget.replaceChildren()
    this.menuTarget.classList.remove(this.visibleClass)
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
    this.#texts.clear()
    this.#selected = null
  }

  get #triggered() {
    const { value, selectionStart } = this.inputTarget
    const start = this.#triggerIndex

    return selectionStart > 0 && start >= 0 && (start === 0 || /\s/.test(value[start - 1])) && !/\s/.test(this.#query)
  }

  get #triggerIndex() {
    const { value, selectionStart } = this.inputTarget
    return value.lastIndexOf(this.triggerValue, selectionStart - 1)
  }

  get #query() {
    return this.inputTarget.value.slice(this.#triggerIndex + 1, this.inputTarget.selectionStart)
  }

  async #load(query) {
    this.#request?.abort()
    this.#request = new AbortController()

    try {
      this.#show(await this.#fetchItems(query, this.#request.signal))
    } catch (error) {
      if (error.name !== "AbortError") {
        throw error
      }
    }
  }

  async #fetchItems(query, signal) {
    const url = new URL(this.srcValue, window.location.origin)
    url.searchParams.set("filter", query)

    const response = await fetch(url, { signal, headers: { Accept: "text/html" } })

    if (response.ok) {
      const html = new DOMParser().parseFromString(await response.text(), "text/html")
      return Array.from(html.querySelectorAll("lexxy-prompt-item"))
    } else {
      throw new Error(`Prompt items failed to load: ${response.status}`)
    }
  }

  #show(promptItems) {
    this.close()

    for (const [ index, promptItem ] of promptItems.entries()) {
      const item = document.createElement("li")
      item.id = `${this.menuTarget.id}-option-${index}`
      item.classList.add(this.optionClass)
      item.setAttribute("role", "option")
      item.dataset.action = "mousedown->text-prompt#pick"
      item.append(promptItem.querySelector("template[type=menu]").content.cloneNode(true))
      this.#texts.set(item, promptItem.querySelector("template[type=text]").content.textContent.trim())
      this.menuTarget.append(item)
    }

    if (this.#open) {
      this.#select(this.menuTarget.firstElementChild)
      this.menuTarget.classList.add(this.visibleClass)
      this.inputTarget.setAttribute("aria-expanded", "true")
      this.#placeWithinView()
    }
  }

  get #open() {
    return this.#texts.size > 0
  }

  #select(item) {
    this.#selected?.removeAttribute("aria-selected")
    this.#selected = item
    item.setAttribute("aria-selected", "true")
    this.inputTarget.setAttribute("aria-activedescendant", item.id)
    item.scrollIntoView({ block: "nearest" })
  }

  #placeWithinView() {
    this.menuTarget.classList.remove(this.aboveClass)

    if (this.menuTarget.getBoundingClientRect().bottom > this.#visibleBottom) {
      this.menuTarget.classList.add(this.aboveClass)
    }
  }

  get #visibleBottom() {
    return Math.min(this.#scrollContainer.getBoundingClientRect().bottom, window.visualViewport.height)
  }

  get #scrollContainer() {
    let element = this.element.parentElement

    while (element !== document.documentElement && getComputedStyle(element).overflowY === "visible") {
      element = element.parentElement
    }

    return element
  }

  #move(event, step) {
    const items = Array.from(this.menuTarget.children)
    const next = items[items.indexOf(this.#selected) + step]

    event.preventDefault()
    if (next) {
      this.#select(next)
    }
  }

  #halt(event) {
    event.preventDefault()
    event.stopPropagation()
  }

  #insert(item) {
    const { value, selectionStart } = this.inputTarget
    const start = this.#triggerIndex
    const text = this.#texts.get(item)

    this.inputTarget.value = value.slice(0, start) + text + value.slice(selectionStart)
    this.inputTarget.setSelectionRange(start + text.length, start + text.length)
    this.inputTarget.focus()
    this.close()
  }
}
