class EmailDigest::DeliverJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.deliver_digest
  end
end
