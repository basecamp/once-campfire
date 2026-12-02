require "test_helper"

class GuestsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @room = rooms(:designers)
    @room.reset_guest_join_code
  end

  test "new shows the sign-up form, posting back to the invite link" do
    get guest_join_url(@room.guest_join_code)

    assert_response :success
    assert_select "form[action=?]", guest_join_path(@room.guest_join_code)
  end

  test "new rejects unknown and turned-off links" do
    get guest_join_url("nope-nope-nope")
    assert_response :not_found

    code = @room.guest_join_code
    @room.disable_guest_invites
    get guest_join_url(code)
    assert_response :not_found
  end

  test "a room opened to everyone no longer admits guests through its old link" do
    @room.becomes!(Rooms::Open).save!

    get guest_join_url(@room.guest_join_code)

    assert_response :not_found
  end

  test "create signs the guest up into the room and only that room" do
    assert_difference -> { User.guest.count }, +1 do
      post guest_join_url(@room.guest_join_code), params: { user: { name: "Client", email_address: "client@example.com", password: "secret123456" } }
    end

    assert_redirected_to room_url(@room)
    assert cookies[:session_token].present?

    guest = User.find_by!(email_address: "client@example.com")
    assert guest.guest?
    assert_equal [ @room ], guest.rooms
  end

  test "create with an email already on the account sends them to sign in" do
    assert_no_difference -> { User.count } do
      post guest_join_url(@room.guest_join_code), params: { user: { name: "Kevin", email_address: users(:kevin).email_address, password: "secret123456" } }
    end

    assert_redirected_to new_session_url(email_address: users(:kevin).email_address)
  end

  test "signed-in people are sent home instead" do
    sign_in :kevin

    get guest_join_url(@room.guest_join_code)

    assert_redirected_to root_url
  end
end
