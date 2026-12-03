class Message::TranscodeVideoJob < ApplicationJob
  queue_as :transcoding

  discard_on ActiveJob::DeserializationError

  def perform(message)
    message.transcode_video
  end
end
