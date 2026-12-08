# MySQL's full-text index only sees committed rows, and a test's transaction is never committed
module SearchTestHelper
  extend ActiveSupport::Concern

  included do
    self.use_transactional_tests = false if Campfire.db_adapter.mysql?
  end
end
