# Maps an id in an export to the record it became, so a retry or a second upload finds it instead of creating it again
class Import::Origin < ApplicationRecord
  belongs_to :record, polymorphic: true

  class << self
    def record_for(key)
      find_by(key: key)&.record
    end

    # Looks again inside the transaction, which SQLite holds exclusively, so two writers can't both create the record.
    # Other databases lock only rows, so the writers take turns on the account's.
    def find_or_create(key)
      transaction do
        Account.lock.sole

        if record = record_for(key)
          record
        else
          yield.tap { find_or_initialize_by(key: key).update!(record: it) }
        end
      end
    end
  end
end
