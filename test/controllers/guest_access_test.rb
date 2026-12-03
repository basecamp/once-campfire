require "test_helper"

# What a guest can and can't reach. Guests see only their rooms and the people in them.
class GuestAccessTest < ActionDispatch::IntegrationTest
  setup do
    @room = rooms(:designers)
    @guest = @room.admit_guest name: "Client", email_address: "client@example.com", password: "secret123456"
    sign_in @guest
  end

  test "a guest can open their room but no other" do
    get room_url(@room)
    assert_response :success

    get room_url(rooms(:hq))
    assert_redirected_to root_url
  end

  test "a guest's sidebar lists only their room and offers only their roommates" do
    get user_sidebar_url

    assert_select "#shared_rooms .sidebar-item", count: 1
    assert_select "#shared_rooms", text: /Designers/
    assert_select ".sidebar-item--placeholder", text: /Bender/, count: 0
    assert_select ".sidebar-item--placeholder", text: /Kevin/
  end

  test "a guest's sidebar has no room creation or account settings" do
    get user_sidebar_url

    assert_select "a[href=?]", new_rooms_open_path, count: 0
    assert_select "a[href=?]", edit_account_path, count: 0
    assert_select "div.sidebar-workspace", text: /#{accounts(:signal).name}/
  end

  test "autocomplete offers a guest only their roommates" do
    get autocompletable_users_url(format: :json)

    names = response.parsed_body.map { it["name"] }
    assert_includes names, users(:kevin).name
    assert_not_includes names, users(:bender).name
  end

  test "a guest can see their roommates' profiles but no one else's" do
    get user_url(users(:kevin))
    assert_response :success

    assert_raises ActiveRecord::RecordNotFound do
      get user_url(users(:bender))
    end
  end

  test "a guest can message a roommate directly" do
    assert_difference -> { Rooms::Direct.count }, +1 do
      post rooms_directs_url, params: { user_ids: [ users(:kevin).id ] }
    end

    assert_equal [ @guest, users(:kevin) ].sort_by(&:id), Rooms::Direct.last.users.sort_by(&:id)
  end

  test "a guest can't message someone they don't share a room with" do
    post rooms_directs_url, params: { user_ids: [ users(:bender).id ] }

    assert_empty @guest.rooms.directs & users(:bender).rooms
  end

  test "a guest can't create rooms" do
    post rooms_opens_url, params: { room: { name: "Mine" } }
    assert_response :forbidden

    post rooms_closeds_url, params: { room: { name: "Mine" } }
    assert_response :forbidden
  end

  test "a guest can't open room settings, which list everyone on the account" do
    get edit_rooms_closed_url(@room)
    assert_response :forbidden

    get room_url(@room)
    assert_select "a[href=?]", edit_rooms_closed_path(@room), count: 0
  end

  test "a guest can't open the account page, which shows the join link and everyone on the account" do
    get edit_account_url
    assert_response :forbidden

    get account_users_url
    assert_response :forbidden
  end

  test "staff can see and message guests" do
    sign_in :kevin

    get autocompletable_users_url(format: :json)
    assert_includes response.parsed_body.map { it["name"] }, @guest.name

    post rooms_directs_url, params: { user_ids: [ @guest.id ] }
    assert_includes Rooms::Direct.last.users, @guest
  end

  test "administrators see guests on the account page, without the administrator toggle" do
    sign_in :david

    get edit_account_url

    assert_select ".guest-badge", text: "Guest"
    assert_select "##{dom_id(@guest, :role)}", count: 0
  end
end
