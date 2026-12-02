# Rooms where only a subset of all users on the account have been explicited granted membership.
class Rooms::Closed < Room
  include GuestInvitable
end
