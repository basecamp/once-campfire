class EmailNotification::DeliverAllJob < ApplicationJob
  def perform
    EmailNotification.deliver_all
  end
end
