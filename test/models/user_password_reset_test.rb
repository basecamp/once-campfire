require "test_helper"

# Outside the usual test transaction, so resets on other connections commit like separate requests would
class UserPasswordResetTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  teardown { ActiveRecord::FixtureSet.reset_cache }

  test "two resets with the same token at the same time can't both win" do
    token = users(:david).password_reset_token
    passwords = [ "a new secret123456", "another secret123456" ]

    results = while_another_request_writes(passwords.map { |password| -> { User.reset_password(token, password) } })

    assert_equal 1, results.compact.size
    assert users(:david).reload.authenticate(passwords[results.index(&:present?)])
  end

  test "a reset doesn't trust a lookup of its token cached earlier in the request" do
    token = users(:david).password_reset_token

    User.cache do
      User.active.find_by_password_reset_token(token)
      Thread.new { ActiveRecord::Base.connection_pool.with_connection { User.reset_password(token, "a new secret123456") } }.join

      assert_nil User.reset_password(token, "another secret123456")
    end

    assert users(:david).reload.authenticate("a new secret123456")
  end

  private
    # Holds the database's write lock until every reset has started, so they all reach their lookups before any can finish
    def while_another_request_writes(resets)
      threads = nil
      started = Queue.new
      writer = ActiveRecord::Base.connection_pool.checkout

      writer.transaction do
        writer.execute "UPDATE accounts SET updated_at = updated_at"
        threads = resets.map do |reset|
          Thread.new { ActiveRecord::Base.connection_pool.with_connection { started << true; reset.call } }
        end
        resets.size.times { started.pop }
        sleep 0.05
      end

      threads.map(&:value)
    ensure
      ActiveRecord::Base.connection_pool.checkin(writer)
    end
end
