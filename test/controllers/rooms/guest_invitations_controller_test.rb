require "test_helper"

class Rooms::GuestInvitationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @room = rooms(:designers)
  end

  test "an administrator turns the link on, replaces it and turns it off" do
    sign_in :david

    post room_guest_invitation_url(@room)
    assert_redirected_to edit_rooms_closed_url(@room)
    first_code = @room.reload.guest_join_code
    assert first_code.present?

    post room_guest_invitation_url(@room)
    assert_not_equal first_code, @room.reload.guest_join_code

    delete room_guest_invitation_url(@room)
    assert_nil @room.reload.guest_join_code
  end

  test "the room's creator can manage the link" do
    room = Rooms::Closed.create_for({ name: "Client room", creator: users(:kevin) }, users: [ users(:kevin) ])
    sign_in :kevin

    post room_guest_invitation_url(room)

    assert room.reload.guest_invitable?
  end

  test "other members can't" do
    sign_in :kevin

    post room_guest_invitation_url(@room)

    assert_response :forbidden
    assert_not @room.reload.guest_invitable?
  end

  test "guests can't" do
    guest = @room.admit_guest name: "Client", email_address: "client@example.com", password: "secret123456"
    sign_in guest

    post room_guest_invitation_url(@room)

    assert_response :forbidden
  end

  test "open rooms have no guest link" do
    sign_in :david

    assert_raises ActiveRecord::RecordNotFound do
      post room_guest_invitation_url(rooms(:hq))
    end
  end

  test "the closed room's settings offer the link to people who can administer it" do
    sign_in :david
    get edit_rooms_closed_url(@room)
    assert_select "form[action=?]", room_guest_invitation_path(@room)

    @room.reset_guest_join_code
    get edit_rooms_closed_url(@room)
    assert_select "input[value=?]", guest_join_url(@room.guest_join_code)
  end
end
