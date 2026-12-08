module Campfire
  class << self
    # Read before Rails loads, by config/database.yml
    def db_adapter
      @db_adapter ||= DbAdapter.new(ENV.fetch("DATABASE_ADAPTER", "sqlite"))
    end
  end

  class DbAdapter
    NAMES = %w[ sqlite postgresql mysql ]

    def initialize(name)
      if NAMES.include?(name)
        @name = name
      else
        raise ArgumentError, "DATABASE_ADAPTER must be one of #{NAMES.join(", ")}, not #{name.inspect}"
      end
    end

    def to_s
      @name
    end

    def sqlite?
      @name == "sqlite"
    end

    def postgresql?
      @name == "postgresql"
    end

    def mysql?
      @name == "mysql"
    end
  end
end
