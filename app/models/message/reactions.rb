# Boosts shown the way Slack shows reactions: identical boosts gathered into one pill with
# a count, and toggled by clicking it.
module Message::Reactions
  extend ActiveSupport::Concern

  Reaction = Data.define(:content, :boosts) do
    def boosters
      boosts.map(&:booster).uniq
    end

    def booster_ids
      boosters.map(&:id)
    end

    def count
      boosters.size
    end

    def emoji?
      content.all_emoji?
    end

    def description
      "#{boosters.map(&:name).to_sentence} reacted with #{content}"
    end
  end

  # One reaction per distinct boost content, in the order each was first given.
  def reactions
    ordered = boosts.loaded? ? boosts.sort_by(&:created_at) : boosts.ordered.includes(:booster)
    ordered.group_by(&:content).map { |content, boosts| Reaction.new(content:, boosts:) }
  end

  # Adds the booster's reaction, or takes it away if they had already given it.
  def toggle_boost(content, booster: Current.user)
    return if content.blank?

    transaction do
      given = boosts.where(content:, booster:)

      if given.exists?
        given.destroy_all
        nil
      else
        boosts.create!(content:, booster:)
      end
    end
  end
end
