require "test_helper"

class Import::Slack::PeopleTest < ActiveSupport::TestCase
  test "a member without an email address gets a user of their own" do
    people = people_for("id" => "U05", "name" => "noemail", "profile" => { "real_name" => "No Email" })

    assert_difference -> { User.count }, +1 do
      assert_equal "No Email", people["U05"].name
    end
  end

  test "a member is matched to the user with the same email address, whatever its case" do
    people = people_for("id" => "U01", "name" => "jason", "profile" => { "real_name" => "J", "email" => users(:jason).email_address.upcase })

    assert_equal users(:jason), people["U01"]
  end

  private
    def people_for(member)
      Import::Slack::People.new([ member ], import: imports(:discord))
    end
end
