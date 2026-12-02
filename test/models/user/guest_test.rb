require "test_helper"

class User::GuestTest < ActiveSupport::TestCase
  setup do
    @guest = rooms(:designers).admit_guest name: "Client", email_address: "client@example.com", password: "secret123456"
  end

  test "guests don't join open rooms when they sign up" do
    assert_equal [ rooms(:designers) ], @guest.rooms
  end

  test "guests aren't added when a room is opened to everyone" do
    room = rooms(:watercooler).becomes!(Rooms::Open)
    room.save!

    assert_not_includes room.users, @guest
    assert_includes room.users, users(:kevin)
  end

  test "guests can reach only the people they share a room with" do
    assert_equal users(:david, :jason, :jz, :kevin).including(@guest).sort_by(&:id), @guest.reachable_users.sort_by(&:id)
  end

  test "guests can reach people they share a direct room with" do
    Current.set(user: @guest) do
      Rooms::Direct.find_or_create_for(User.where(id: [ @guest.id, users(:bender).id ]))
    end

    assert_includes @guest.reachable_users, users(:bender)
  end

  test "staff can reach everyone, guests included" do
    assert_equal User.count, users(:kevin).reachable_users.count
    assert_includes users(:kevin).reachable_users, @guest
  end

  test "guests can't create rooms" do
    assert_not @guest.can_create_rooms?(accounts(:signal))
    assert users(:kevin).can_create_rooms?(accounts(:signal))
  end

  test "members can't create rooms when the account restricts it to administrators" do
    account = accounts(:signal)
    account.settings.restrict_room_creation_to_administrators = true

    assert_not users(:kevin).can_create_rooms?(account)
    assert users(:david).can_create_rooms?(account)
  end

  test "new members still join the open rooms" do
    member = User.create!(name: "New", email_address: "new@example.com", password: "secret123456")

    assert_includes member.rooms, rooms(:hq)
  end

  test "a guest made a member joins the open rooms" do
    @guest.update!(role: :member)

    assert_includes @guest.reload.rooms, rooms(:hq)
    assert_includes @guest.rooms, rooms(:pets)
  end
end
