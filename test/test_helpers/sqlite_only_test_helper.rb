# For tests of what only SQLite does. With another database their class runs no tests at all, rather than skipping
# them in setup, which would still run their teardown.
module SqliteOnlyTestHelper
  extend ActiveSupport::Concern

  class_methods do
    def runnable_methods
      if Campfire.db_adapter.sqlite?
        super
      else
        []
      end
    end
  end
end
