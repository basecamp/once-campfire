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

  test "Slackbot is a bot, also when it's listed as a person" do
    people = people_for("id" => "USLACKBOT", "name" => "slackbot", "is_bot" => false, "profile" => { "real_name" => "Slackbot" })

    assert people["USLACKBOT"].bot?
  end

  test "an app that doesn't say its name keeps its bot after the bot is renamed" do
    bot = people_for("id" => "U01").author_of("bot_id" => "B01")
    bot.update!(name: "Deploys")

    assert_equal bot, people_for("id" => "U01").author_of("bot_id" => "B01")
  end

  private
    def people_for(member)
      Import::Slack::People.new([ member ], import: imports(:discord))
    end
end
