require "application_system_test_case"

class SessionResetTest < ApplicationSystemTestCase
  test "resetting the session clears cookies and storage" do
    visit root_url
    execute_script "document.cookie = 'probe=1'; localStorage.setItem('probe', '1'); sessionStorage.setItem('probe', '1')"

    Capybara.reset_sessions!
    visit root_url

    assert_equal [ false, nil, nil ],
      evaluate_script("[ document.cookie.includes('probe=1'), localStorage.getItem('probe'), sessionStorage.getItem('probe') ]")
  end
end
