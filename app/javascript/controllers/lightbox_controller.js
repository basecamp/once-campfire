import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "image", "dialog", "zoomedImage", "download", "share" ]

  open(event) {
    event.preventDefault()

    this.dialogTarget.showModal()
    this.#set(event.target.closest("a"))
  }

  reset() {
    this.zoomedImageTarget.src = ""
    this.downloadTarget.href = ""
    this.#setShare({ lightboxUrlValue: "", lightboxFilenameValue: "", lightboxTypeValue: "" })
  }

  #set(target) {
    this.zoomedImageTarget.src = target.href
    this.downloadTarget.href = target.dataset.lightboxUrlValue;
    this.#setShare(target.dataset)
  }

  #setShare({ lightboxUrlValue, lightboxFilenameValue, lightboxTypeValue }) {
    this.shareTarget.dataset.webShareFilenameValue = lightboxFilenameValue
    this.shareTarget.dataset.webShareTypeValue = lightboxTypeValue
    this.shareTarget.dataset.webShareFilesValue = lightboxUrlValue
  }
}
