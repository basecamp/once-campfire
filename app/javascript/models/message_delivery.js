import { delay } from "helpers/timing_helpers"

// Waits between tries, about a minute in all: long enough to ride out a deploy or a dropped connection.
const RETRY_DELAYS = [ 1, 2, 4, 8, 15, 30 ].map(seconds => seconds * 1000)

// The proxy's answers while the app is restarting or unreachable. Any other answer is the app's own, and sending the
// same message again would get the same one.
const UNAVAILABLE_STATUSES = [ 502, 503, 504 ]

const STREAM_CONTENT_TYPE = "text/vnd.turbo-stream.html"

// Delivers one message, trying again while the server can't be reached. Each try must send the same client message
// id, so that the server answers a repeat with the message already posted.
//
// `attempt` makes one try and resolves with { status, contentType, body }, or with null when no answer came back.
// Resolves true once the message is posted, and false when it wasn't.
export async function deliverMessage(attempt) {
  for (const wait of [ 0, ...RETRY_DELAYS ]) {
    await delay(wait)

    const response = await attempt()

    if (!isUnavailable(response)) {
      return handleAnswer(response)
    }
  }

  return false
}

function isUnavailable(response) {
  return response === null || UNAVAILABLE_STATUSES.includes(response.status)
}

// Only a stream answer can carry the posted message, and an error may carry a stream too, such as the notice of a room
// that's gone. A page (the sign-in after the session ended) means the message wasn't posted.
function handleAnswer({ status, contentType, body }) {
  if (contentType?.startsWith(STREAM_CONTENT_TYPE)) {
    Turbo.renderStreamMessage(body)
    return status >= 200 && status < 300
  } else {
    return false
  }
}
