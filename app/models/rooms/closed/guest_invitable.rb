# A closed room can hand out a guest invite link. Anyone who signs up through it joins the
# account as a guest, with access to this room only.
module Rooms::Closed::GuestInvitable
  extend ActiveSupport::Concern

  def guest_invitable?
    guest_join_code.present?
  end

  def reset_guest_join_code
    update! guest_join_code: SecureRandom.alphanumeric(12).scan(/.{4}/).join("-")
  end

  def disable_guest_invites
    update! guest_join_code: nil
  end

  def admit_guest(attributes)
    transaction do
      User.create!(attributes.merge(role: :guest)).tap do |guest|
        memberships.grant_to guest
      end
    end
  end
end
