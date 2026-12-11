require "test_helper"

# Tests run jobs through the test adapter, which never encodes them. In production a Resque worker decodes each job it
# takes off the queue, and a job it can't decode is lost without a trace: the worker dies while reserving it, the pool
# starts another, and nothing lands in the failed queue. A json release that multi_json couldn't call did exactly that
# to every job, push notifications included.
class ResquePayloadTest < ActiveSupport::TestCase
  test "a worker can decode the jobs the app enqueues" do
    payload = {
      "class" => ActiveJob::QueueAdapters::ResqueAdapter::JobWrapper.name,
      "args" => [ Room::PushMessageJob.new(rooms(:designers), messages(:first)).serialize ]
    }

    assert_equal payload, Resque.decode(Resque.encode(payload))
  end
end
