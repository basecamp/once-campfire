require "test_helper"

class AccountsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "edit" do
    get edit_account_url
    assert_response :ok
  end

  test "edit shows whether room creation is restricted to administrators" do
    get edit_account_url
    assert_select "#{setting_switch(:restrict_room_creation_to_administrators)}:not([checked])"

    accounts(:signal).update!(settings: { restrict_room_creation_to_administrators: true })

    get edit_account_url
    assert_select "#{setting_switch(:restrict_room_creation_to_administrators)}[checked][data-action='change->form#submit']"
  end

  test "edit shows whether voice notes are enabled" do
    get edit_account_url
    assert_select "#{setting_switch(:voice_notes_enabled)}[checked]"
    assert_select "input[type=hidden][name='account[settings][voice_notes_enabled]'][value=false]"

    accounts(:signal).update!(settings: { voice_notes_enabled: false })

    get edit_account_url
    assert_select "#{setting_switch(:voice_notes_enabled)}:not([checked])"
    assert_select "input[type=hidden][name='account[settings][voice_notes_enabled]'][value=true]"
  end

  test "update turns voice notes off and leaves the other settings alone" do
    accounts(:signal).update!(settings: { restrict_room_creation_to_administrators: true })

    put account_url, params: { account: { settings: { voice_notes_enabled: "false" } } }

    assert_not accounts(:signal).reload.settings.voice_notes_enabled?
    assert accounts(:signal).settings.restrict_room_creation_to_administrators?
  end

  test "edit offers verifying new people's email addresses only while email is on" do
    get edit_account_url
    assert_select setting_switch(:verify_email_addresses)

    ActionMailer::Base.perform_deliveries = false
    get edit_account_url
    assert_select setting_switch(:verify_email_addresses), count: 0
  ensure
    ActionMailer::Base.perform_deliveries = true
  end

  test "edit offers email notifications and digests only while email is on" do
    get edit_account_url
    assert_select setting_switch(:email_notifications)
    assert_select setting_switch(:email_digests)

    ActionMailer::Base.perform_deliveries = false
    get edit_account_url
    assert_select setting_switch(:email_notifications), count: 0
    assert_select setting_switch(:email_digests), count: 0
  ensure
    ActionMailer::Base.perform_deliveries = true
  end

  test "edit groups administrators separately from members with a divider" do
    get edit_account_url

    assert_response :ok

    # Verify the divider exists between administrator and member sections
    assert_select "turbo-frame#account_users hr.separator.full-width"

    # Verify administrators appear before the divider and members appear after
    # by checking the order of user names in the response body
    administrators = users(:david, :jason).map(&:name)
    members = users(:jz, :kevin).map(&:name)

    response_body = response.body

    # Find positions of divider and user names
    divider_position = response_body.index('hr class="separator full-width"')
    assert divider_position, "Divider should exist in the response"

    administrators.each do |name|
      name_position = response_body.index("<strong>#{name}</strong>")
      assert name_position, "Administrator #{name} should appear in the response"
      assert name_position < divider_position, "Administrator #{name} should appear before the divider"
    end

    members.each do |name|
      name_position = response_body.index("<strong>#{name}</strong>")
      assert name_position, "Member #{name} should appear in the response"
      assert name_position > divider_position, "Member #{name} should appear after the divider"
    end
  end

  test "edit lists a page of members and the next page carries on from it" do
    User.insert_all 501.times.map { |i| { name: "Member #{i}", email_address: "member#{i}@37signals.com" } }
    users(:kevin).banned!

    get edit_account_url
    first_page = listed_user_ids
    get account_users_url(page: 2, format: :turbo_stream)
    next_page = listed_user_ids

    assert_not_empty next_page
    assert_equal User.where(status: [ :active, :banned ]).without_bots.ids.sort, (first_page + next_page).sort
  end

  test "update" do
    assert users(:david).administrator?

    put account_url, params: { account: { name: "Different" } }

    assert_redirected_to edit_account_url
    assert_equal accounts(:signal).name, "Different"
  end

  test "non-admins cannot update" do
    sign_in :kevin
    assert users(:kevin).member?

    put account_url, params: { account: { name: "Different" } }
    assert_response :forbidden
  end

  test "a logo with more pixels than the limit isn't saved" do
    put account_url, params: { account: { logo: fixture_file_upload("oversized.png", "image/png") } }

    assert_redirected_to edit_account_url
    assert_equal "Logo is too large or can't be read", flash[:alert]
    assert_not accounts(:signal).reload.logo.attached?
  end

  private
    def listed_user_ids
      response.body.scan(%r{href="/users/(\d+)"}).flatten.map(&:to_i)
    end

    def setting_switch(setting)
      "form:has(input[name='account[settings][#{setting}]']) input.switch__input[type=checkbox]"
    end
end
