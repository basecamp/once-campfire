class Notification::CreateJob < ApplicationJob
  def perform(message)
    Notification.create_for(message)
  end
end
