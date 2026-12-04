import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "zone", "name", "bar" ]
  static classes = [ "uploading" ]

  start({ target }) {
    this.zoneTarget.classList.add(this.uploadingClass)
    this.nameTarget.textContent = target.files[0].name
  }

  update({ detail: { progress } }) {
    this.barTarget.style.setProperty("--upload-progress", `${progress}%`)
  }

  reset() {
    this.zoneTarget.classList.remove(this.uploadingClass)
    this.nameTarget.textContent = ""
    this.barTarget.style.removeProperty("--upload-progress")
  }
}
