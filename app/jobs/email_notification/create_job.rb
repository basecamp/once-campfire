class EmailNotification::CreateJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(message)
    EmailNotification.create_for(message)
  end
end
