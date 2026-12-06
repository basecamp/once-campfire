export function formatTime(seconds) {
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor(seconds % 3600 / 60)
  const secs = String(Math.floor(seconds % 60)).padStart(2, "0")

  if (hours > 0) {
    return `${hours}:${String(minutes).padStart(2, "0")}:${secs}`
  } else {
    return `${minutes}:${secs}`
  }
}
