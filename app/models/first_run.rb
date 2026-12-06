class FirstRun
  ACCOUNT_NAME = "Campfire"
  FIRST_ROOM_NAME = "All Talk"

  def self.create!(user_params)
    ApplicationRecord.transaction do
      Account.create!(name: ACCOUNT_NAME)
      administrator = User.create!(user_params.merge(role: :administrator))
      Rooms::Open.create!(name: FIRST_ROOM_NAME, creator: administrator).memberships.grant_to administrator

      administrator
    end
  end
end
