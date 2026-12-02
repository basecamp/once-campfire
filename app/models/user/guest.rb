# Guests are people from outside the team, such as clients, who join through a room's guest
# invite link. They belong only to the rooms they're given, and see only the people in those
# rooms. Staff see guests like anyone else, and can message them directly.
module User::Guest
  extend ActiveSupport::Concern

  included do
    scope :without_guests, -> { where.not(role: :guest) }

    # A lambda, not the method's name: Rails keeps only one commit callback per method name, so naming it would
    # replace the after_create_commit that grants open rooms to new members.
    after_update_commit -> { grant_membership_to_open_rooms }, if: -> { saved_change_to_role?(from: "guest") }
  end

  # The people this user can see, mention and message directly.
  def reachable_users
    if guest?
      User.where(id: Membership.where(room_id: memberships.select(:room_id)).select(:user_id))
    else
      User.all
    end
  end

  def can_create_rooms?(account = Current.account)
    !guest? && (administrator? || !account.settings.restrict_room_creation_to_administrators?)
  end
end
