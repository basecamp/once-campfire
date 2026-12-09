class EmailDigest::DeliverAllJob < ApplicationJob
  def perform
    EmailDigest.deliver_all
  end
end
