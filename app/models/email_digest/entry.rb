# A room's unread messages since the digest's start. A shared room's unread_at is its first unread message, so
# everything after it is unread. A direct's moves with every message, which leaves only its latest one.
class EmailDigest::Entry
  PREVIEW_SIZE = 3

  attr_reader :room

  delegate :direct?, to: :room

  def initialize(membership, since)
    @membership, @room = membership, membership.room
    @messages = room.messages.where(created_at: [ membership.unread_at, since ].max..).where.not(creator_id: membership.user_id)
  end

  def any?
    messages_count.nonzero?
  end

  def messages_count
    @messages_count ||= @messages.count
  end

  def previews
    @previews ||= @messages.with_creator.with_rich_text_body.order(created_at: :desc).limit(PREVIEW_SIZE).to_a.reverse
  end

  def more_count
    messages_count - previews.size
  end

  # Directs first, then the busiest rooms
  def position
    [ direct? ? 0 : 1, -messages_count ]
  end
end
