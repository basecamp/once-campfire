class EmailNotification::DeliverJob < ApplicationJob
  queue_as :email

  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.deliver_email_notifications
  end
end
