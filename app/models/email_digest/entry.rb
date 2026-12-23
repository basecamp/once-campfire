# A room's unread messages since the digest's start. A shared room's unread_at is its first unread message, so
# everything after it is unread. A direct's moves with every message, which leaves only its latest one.
class EmailDigest::Entry
  PREVIEW_SIZE = 3

  attr_reader :room

  delegate :direct?, to: :room

  def initialize(membership, since, user: membership.user)
    @membership, @room, @user = membership, membership.room, user
    @messages = room.messages.where(created_at: [ membership.unread_at, since ].max..).where.not(creator_id: membership.user_id)
  end

  def any?
    messages_count.nonzero?
  end

  def messages_count
    @messages_count ||= @messages.count
  end

  def mentioned?
    return false if direct?

    @mentioned = mentioned_messages.exists? if @mentioned.nil?
    @mentioned
  end

  def previews
    @previews ||=
      if direct? || messages_count <= PREVIEW_SIZE
        latest_messages(PREVIEW_SIZE)
      else
        mentions = latest_mentions(PREVIEW_SIZE)
        remaining = PREVIEW_SIZE - mentions.size
        fillers = remaining.positive? ? latest_messages(remaining, excluding: mentions) : []
        (mentions + fillers).sort_by { [ it.created_at, it.id ] }
      end
  end

  def more_count
    messages_count - previews.size
  end

  # Directs first, then rooms with mentions, then rooms following everything, then the busiest rooms
  def position
    priority =
      if direct?
        0
      elsif mentioned?
        1
      elsif @membership.involved_in_everything?
        2
      else
        3
      end

    [ priority, -messages_count ]
  end

  private
    def mentioned_messages
      @messages.joins(:rich_text_body).where(
        "action_text_rich_texts.body LIKE ?",
        "%#{ActiveRecord::Base.sanitize_sql_like(@user.attachable_sgid)}%"
      )
    end

    def latest_mentions(limit)
      mentioned_messages.with_creator.with_rich_text_body.order(created_at: :desc, id: :desc).limit(limit).to_a
        .select { it.mentionees.include?(@user) }
    end

    def latest_messages(limit, excluding: [])
      scope = excluding.any? ? @messages.where.not(id: excluding.map(&:id)) : @messages
      scope.with_creator.with_rich_text_body.order(created_at: :desc, id: :desc).limit(limit).to_a.reverse
    end
end
