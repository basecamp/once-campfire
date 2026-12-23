class Notification::CreateJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(message)
    Notification.create_for(message)
  end
end
