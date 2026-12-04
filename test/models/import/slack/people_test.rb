require "test_helper"

class Import::Slack::PeopleTest < ActiveSupport::TestCase
  test "a member without an email address gets a user of their own" do
    people = Import::Slack::People.new([ { "id" => "U05", "name" => "noemail", "profile" => { "real_name" => "No Email" } } ], fallback: users(:david))

    assert_difference -> { User.count }, +1 do
      assert_equal "No Email", people["U05"].name
    end
  end

  test "a member is matched to the user with the same email address" do
    people = Import::Slack::People.new([ { "id" => "U01", "name" => "jason", "profile" => { "real_name" => "J", "email" => users(:jason).email_address } } ], fallback: users(:david))

    assert_equal users(:jason), people["U01"]
  end
end
