class Import < ApplicationRecord
  STALLED_AFTER = 10.minutes

  belongs_to :creator, class_name: "User", default: -> { Current.user }

  has_one_attached :export

  enum :status, %i[ pending processing completed failed ], default: :pending

  validates :export, presence: true

  scope :running, -> { where(status: %i[ pending processing ], updated_at: STALLED_AFTER.ago..) }

  after_create_commit :process_later

  broadcasts_refreshes

  def process_later
    ImportJob.perform_later(self)
  end

  def retry_later
    update!(status: :pending, failure: nil)
    process_later
  end

  # Records are written once each, so an import that stopped can run again from the start. One that finds another
  # import running waits its turn.
  def process
    if claim
      import
    else
      ImportJob.set(wait: 1.minute).perform_later(self)
    end
  end

  def stalled?
    processing? && updated_at < STALLED_AFTER.ago
  end

  def stopped?
    failed? || stalled?
  end

  def stopped_reason
    if stalled?
      "stalled"
    else
      failure
    end
  end

  def rooms_found(count)
    update!(rooms_total: count)
  end

  def room_imported(room)
    room.update_column :updated_at, Time.current
    increment!(:rooms_imported)
    broadcast_refresh
  end

  # Keeps a long import from looking stalled while it works through one big room
  def progressed
    if updated_at < 1.minute.ago
      touch
    end
  end

  private
    # Two imports writing at once could each miss the other's records and create them twice. Rails begins SQLite
    # transactions immediate, so checking for another running import and claiming this one can't interleave.
    def claim
      transaction do
        if Import.processing.where.not(id: id).where(updated_at: STALLED_AFTER.ago..).none?
          update!(status: :processing, failure: nil, rooms_imported: 0)
        end
      end
    end

    # Touching rooms and messages is off while it runs, or every message would touch its room and every boost its
    # message. Each room is touched once, when it's done.
    def import
      Current.set(user: creator) do
        Room.no_touching do
          Message.no_touching do
            export.open { |file| Import::Archive.open(file.path) { import_from it } }
          end
        end
      end

      completed!
      export.purge_later
    rescue Import::Unreadable
      update!(status: :failed, failure: "unreadable")
    rescue Import::TooLarge
      update!(status: :failed, failure: "too_large")
    rescue => error
      update!(status: :failed, failure: "crashed")
      raise error
    end

    def import_from(archive)
      if importer = [ Import::Slack, Import::Discord ].map { it.new(archive, import: self) }.find(&:readable?)
        update!(source: importer.class.name.demodulize.downcase)
        importer.import
      else
        raise Import::Unreadable, "This isn't a Slack or Discord export"
      end
    end
end
