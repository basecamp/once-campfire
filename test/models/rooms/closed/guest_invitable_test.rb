require "test_helper"

class Rooms::Closed::GuestInvitableTest < ActiveSupport::TestCase
  setup do
    @room = rooms(:designers)
  end

  test "a room has no guest invite link until one is made" do
    assert_not @room.guest_invitable?

    @room.reset_guest_join_code

    assert @room.guest_invitable?
    assert_match /\A\w{4}-\w{4}-\w{4}\z/, @room.guest_join_code
  end

  test "replacing the link changes it" do
    @room.reset_guest_join_code

    assert_changes -> { @room.guest_join_code } do
      @room.reset_guest_join_code
    end
  end

  test "turning off guest invites removes the link" do
    @room.reset_guest_join_code
    @room.disable_guest_invites

    assert_not @room.reload.guest_invitable?
  end

  test "admitting a guest gives them this room only" do
    guest = @room.admit_guest name: "Client", email_address: "client@example.com", password: "secret123456"

    assert guest.guest?
    assert_equal [ @room ], guest.rooms
  end

  test "admitting a guest with an email already on the account fails without leaving anything behind" do
    assert_no_difference -> { User.count }, -> { Membership.count } do
      assert_raises ActiveRecord::RecordNotUnique do
        @room.admit_guest name: "Kevin again", email_address: users(:kevin).email_address, password: "secret123456"
      end
    end
  end
end
