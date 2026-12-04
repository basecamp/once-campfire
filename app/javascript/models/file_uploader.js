export default class FileUploader {
  constructor(file, url, clientMessageId, progressCallback) {
    this.file = file
    this.url = url
    this.clientMessageId = clientMessageId
    this.progressCallback = progressCallback
  }

  // Resolves with the answer, as deliverMessage expects it, or with null when none came back (status 0, as when the
  // network is down).
  upload() {
    const formdata = new FormData()
    formdata.append("message[attachment]", this.file)
    formdata.append("message[client_message_id]", this.clientMessageId)

    const req = new XMLHttpRequest()
    req.open("POST", this.url)
    req.setRequestHeader("Accept", "text/vnd.turbo-stream.html, text/html")
    req.upload.addEventListener("progress", this.#uploadProgress.bind(this))

    const result = new Promise(resolve => {
      req.addEventListener("loadend", () => {
        if (req.status === 0) {
          resolve(null)
        } else {
          resolve({ status: req.status, contentType: req.getResponseHeader("Content-Type"), body: req.response })
        }
      })
    })

    req.send(formdata)
    return result
  }

  #uploadProgress(event) {
    if (event.lengthComputable) {
      const percent = Math.round((event.loaded / event.total) * 100)
      this.progressCallback(percent, this.clientMessageId, this.file)
    }
  }
}
